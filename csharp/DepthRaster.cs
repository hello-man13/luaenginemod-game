// Depth-buffer rasterizer ("auto layering") for the Lua 3D engine.
//
// The Lua game draws by painting far things first and near things last.
// That can put small blocks in the wrong order (they vanish or show through).
// Here every pixel remembers how far away it is, so the nearest surface
// always wins, whatever order the triangles come in.
//
// Lua hands over triangles in one float buffer (see TRI_FLOATS); C# draws
// them into a colour buffer on all CPU cores; Lua shows that buffer with SDL.
// Lua calls the functions below straight through LuaJIT FFI (function
// pointers), so there is no per-call marshalling cost.

using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Threading.Tasks;

public static unsafe class DepthRaster
{
    // per triangle: 3 x (screen x, screen y, depth z, u, v, r, g, b, a), texture id, layer
    //   layer 0: background (sky)          - painted in order, keeps no depth
    //   layer 1: ground and things on it   - painted in order (decals never fight),
    //                                        keeps its depth for hiding things behind hills
    //   layer 2: objects                   - nearest wins (the depth buffer)
    public const int VERT_FLOATS = 9;
    public const int TRI_FLOATS = VERT_FLOATS * 3 + 2;
    // an object only goes behind the ground if the ground is clearly nearer
    // (things standing on it may sink in a few centimetres)
    const float GROUND_BIAS = 1.03f;

    class Texture { public int w, h; public uint[] px; public bool opaque; }
    static Texture[] textures = new Texture[256];

    // triangles sorted into horizontal bands of the screen (one list per band)
    const int BAND_ROWS = 16;

    // Two frames on the go: while C# paints one picture (in the background),
    // Lua already hands over the triangles of the next one.
    class Slot
    {
        public int width, height;
        public uint[] color = new uint[0];
        public float[] depth = new float[0]; // 1 / z (bigger = nearer); 0 = nothing yet
        public GCHandle colorHandle;
        public float[] frame = new float[TRI_FLOATS * 65536];
        public int count;
        public bool[] solid = new bool[65536];
        public byte[] layerOf = new byte[65536];
        public int[][] bandTris = new int[0][];
        public int[] bandCount = new int[0];
        public Task task;
    }
    static readonly Slot[] slots = { new Slot(), new Slot() };
    static int current;                  // the slot Lua is filling
    static int latest = -1, before = -1; // slots handed to Finish, newest first

    public static int TrianglesLastFrame;
    public static double MsLastFrame;

    // ------------------------------------------------------------------ calls from Lua

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate IntPtr BeginFn(int w, int h);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate void DrawFn(float* tris, int count);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate void FinishFn();
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate IntPtr WaitFn(int back);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate void TextureFn(int id, uint* pixels, int w, int h, int pitch);

    /// New frame: (re)size, clear. Returns the colour buffer (ARGB, w*h).
    public static IntPtr Begin(int w, int h)
    {
        Slot slot = slots[current];
        if (slot.task != null) slot.task.Wait(); // (it was shown a frame ago: done)
        if (w != slot.width || h != slot.height || slot.color.Length == 0)
        {
            if (slot.colorHandle.IsAllocated) slot.colorHandle.Free();
            slot.width = w; slot.height = h;
            slot.color = new uint[w * h];
            slot.depth = new float[w * h];
            slot.colorHandle = GCHandle.Alloc(slot.color, GCHandleType.Pinned);
        }
        // (the picture is cleared by the painting tasks, each band its own
        // rows on its own core: much faster than one big clear here)
        slot.count = 0;
        TrianglesLastFrame = 0;
        return slot.colorHandle.AddrOfPinnedObject();
    }

    /// Keeps a copy of a texture (ARGB pixels) under a number.
    public static void SetTexture(int id, uint* pixels, int w, int h, int pitch)
    {
        var t = new Texture { w = w, h = h, px = new uint[w * h], opaque = true };
        int stride = pitch / 4;
        for (int y = 0; y < h; y++)
            for (int x = 0; x < w; x++)
            {
                uint p = pixels[y * stride + x];
                t.px[y * w + x] = p;
                if ((p >> 24) != 255) t.opaque = false;
            }
        if (id <= 0) return;
        if (id >= textures.Length) Array.Resize(ref textures, Math.Max(id + 1, textures.Length * 2));
        textures[id] = t;
    }

    /// Adds triangles to this frame (they are drawn in Finish).
    public static void Draw(float* tris, int count)
    {
        Slot slot = slots[current];
        if (count <= 0 || slot.width == 0) return;
        int need = (slot.count + count) * TRI_FLOATS;
        if (need > slot.frame.Length) Array.Resize(ref slot.frame, Math.Max(need, slot.frame.Length * 2));
        Marshal.Copy((IntPtr)tris, slot.frame, slot.count * TRI_FLOATS, count * TRI_FLOATS);
        slot.count += count;
        TrianglesLastFrame += count;
    }

    /// Starts painting the frame in the background; the next Begin fills
    /// the other slot. Wait gives the finished picture.
    public static void Finish()
    {
        Slot slot = slots[current];
        slot.task = Task.Run(() => Raster(slot));
        before = latest;
        latest = current;
        current = 1 - current;
    }

    /// Waits for a picture and returns it (ARGB, w*h): back 0 = the frame just
    /// finished, back 1 = the one before. Zero if there is none.
    public static IntPtr Wait(int back)
    {
        int index = back == 0 ? latest : before;
        if (index < 0) return IntPtr.Zero;
        Slot slot = slots[index];
        if (slot.task != null) slot.task.Wait();
        return slot.colorHandle.IsAllocated ? slot.colorHandle.AddrOfPinnedObject() : IntPtr.Zero;
    }

    /// Paints a frame. Solid triangles go near to far, so hidden pixels are
    /// thrown away cheaply; see-through ones go after, in the order given.
    static void Raster(Slot slot)
    {
        int count = slot.count;
        int width = slot.width, height = slot.height;
        if (width == 0) return;
        if (count <= 0)
        {
            Array.Clear(slot.depth, 0, slot.depth.Length);
            Array.Clear(slot.color, 0, slot.color.Length);
            return;
        }
        bool[] solid = slot.solid;
        byte[] layerOf = slot.layerOf;
        var watch = System.Diagnostics.Stopwatch.StartNew();
        if (solid.Length < count)
        {
            solid = slot.solid = new bool[Math.Max(count, solid.Length * 2)];
            layerOf = slot.layerOf = new byte[solid.Length];
        }
        int[][] bandTris = slot.bandTris;
        int[] bandCount = slot.bandCount;
        // the screen is cut into bands of rows; each task draws one band, so no
        // two tasks ever touch the same pixel (no locks). First, list which
        // triangles reach each band, so a band only looks at its own triangles.
        int bands = (height + BAND_ROWS - 1) / BAND_ROWS;
        if (bandTris.Length != bands)
        {
            bandTris = slot.bandTris = new int[bands][];
            for (int b = 0; b < bands; b++) bandTris[b] = new int[256];
            bandCount = slot.bandCount = new int[bands];
        }
        else Array.Clear(bandCount, 0, bands);
        fixed (float* all = slot.frame)
        {
            for (int i = 0; i < count; i++)
            {
                float* t = all + i * TRI_FLOATS;
                if (t[2] <= 0 || t[11] <= 0 || t[20] <= 0) continue;
                float lo = Math.Min(t[1], Math.Min(t[10], t[19]));
                float hi = Math.Max(t[1], Math.Max(t[10], t[19]));
                float left = Math.Min(t[0], Math.Min(t[9], t[18]));
                float right = Math.Max(t[0], Math.Max(t[9], t[18]));
                if (hi < 0 || lo >= height || right < 0 || left >= width) continue;
                int texId = (int)t[27];
                Texture tex = texId > 0 && texId < textures.Length ? textures[texId] : null;
                layerOf[i] = (byte)Math.Max(0, Math.Min(2, (int)t[28]));
                solid[i] = t[8] >= 254.5f && t[17] >= 254.5f && t[26] >= 254.5f && (tex == null || tex.opaque);
                int b0 = Math.Max(0, (int)lo / BAND_ROWS);
                int b1 = Math.Min(bands - 1, (int)hi / BAND_ROWS);
                for (int b = b0; b <= b1; b++)
                {
                    int n = bandCount[b];
                    if (n == bandTris[b].Length) Array.Resize(ref bandTris[b], n * 2);
                    bandTris[b][n] = i;
                    bandCount[b] = n + 1;
                }
            }
        }
        Parallel.For(0, bands, band =>
        {
            int y0 = band * BAND_ROWS;
            int y1 = Math.Min(height, y0 + BAND_ROWS);
            Array.Clear(slot.depth, y0 * width, (y1 - y0) * width);
            Array.Clear(slot.color, y0 * width, (y1 - y0) * width);
            int[] list = bandTris[band];
            int n = bandCount[band];
            fixed (float* all = slot.frame)
            fixed (uint* cbuf = slot.color)
            fixed (float* dbuf = slot.depth)
            {
                // sky, then ground: painted in the order given
                for (int k = 0; k < n; k++)
                    if (layerOf[list[k]] == 0) DrawTriangle(all + list[k] * TRI_FLOATS, y0, y1, cbuf, dbuf, width, 0, 1f);
                for (int k = 0; k < n; k++)
                    if (layerOf[list[k]] == 1) DrawTriangle(all + list[k] * TRI_FLOATS, y0, y1, cbuf, dbuf, width, 1, 1f);
                // objects, solid ones last given first (= near first): an
                // earlier triangle only wins if it is clearly nearer, so later
                // things on the same surface (decals) still end up on top
                for (int k = n - 1; k >= 0; k--)
                    if (layerOf[list[k]] == 2 && solid[list[k]]) DrawTriangle(all + list[k] * TRI_FLOATS, y0, y1, cbuf, dbuf, width, 2, 0.9997f);
                for (int k = 0; k < n; k++)
                    if (layerOf[list[k]] == 2 && !solid[list[k]]) DrawTriangle(all + list[k] * TRI_FLOATS, y0, y1, cbuf, dbuf, width, 2, 1f / 0.9997f);
            }
        });
        MsLastFrame = watch.Elapsed.TotalMilliseconds;
    }

    // ------------------------------------------------------------------ one triangle

    // mode 0: paint, keep no depth; 1: paint, keep ground depth (stored
    // negative); 2: draw where (1/z here) * bias >= what is there.
    static void DrawTriangle(float* t, int bandY0, int bandY1, uint* cbuf, float* dbuf, int width, int mode, float bias)
    {
        float x0 = t[0], y0 = t[1], z0 = t[2];
        float x1 = t[9], y1 = t[10], z1 = t[11];
        float x2 = t[18], y2 = t[19], z2 = t[20];
        if (z0 <= 0 || z1 <= 0 || z2 <= 0) return;

        // screen box of the triangle, cut to this band
        // (pixel centres are at +0.5, so a pixel is inside the box if its centre is)
        int minX = Math.Max(0, (int)Math.Ceiling(Math.Min(x0, Math.Min(x1, x2)) - 0.5f));
        int maxX = Math.Min(width - 1, (int)Math.Floor(Math.Max(x0, Math.Max(x1, x2)) - 0.5f));
        int minY = Math.Max(bandY0, (int)Math.Ceiling(Math.Min(y0, Math.Min(y1, y2)) - 0.5f));
        int maxY = Math.Min(bandY1 - 1, (int)Math.Floor(Math.Max(y0, Math.Max(y1, y2)) - 0.5f));
        if (minX > maxX || minY > maxY) return;

        // edge functions: all three are >= 0 inside (either winding)
        float area = (x0 - x1) * (y2 - y1) - (y0 - y1) * (x2 - x1);
        if (Math.Abs(area) < 1e-6f) return;
        float sgn = area > 0 ? 1f : -1f;
        float e0dx = (y2 - y1) * sgn, e0dy = (x1 - x2) * sgn;
        float e1dx = (y0 - y2) * sgn, e1dy = (x2 - x0) * sgn;
        float e2dx = (y1 - y0) * sgn, e2dy = (x0 - x1) * sgn;
        float px = minX + 0.5f, py = minY + 0.5f;
        float r0 = ((px - x1) * (y2 - y1) - (py - y1) * (x2 - x1)) * sgn;
        float r1 = ((px - x2) * (y0 - y2) - (py - y2) * (x0 - x2)) * sgn;
        float r2 = ((px - x0) * (y1 - y0) - (py - y0) * (x1 - x0)) * sgn;
        float eps = Math.Abs(area) * 1e-5f;

        // 1/z goes straight across the screen: wz = a0*w0 + a1*w1 + a2*w2
        float inv = 1f / Math.Abs(area);
        float w0 = inv / z0, w1 = inv / z1, w2 = inv / z2;

        Texture tex = null;
        int texId = (int)t[27];
        if (texId > 0 && texId < textures.Length) tex = textures[texId];

        bool flat = t[5] == t[14] && t[5] == t[23] && t[6] == t[15] && t[6] == t[24] &&
                    t[7] == t[16] && t[7] == t[25] && t[8] == t[17] && t[8] == t[26];
        // the common case: one solid colour, no texture -> just write it
        bool simple = flat && tex == null && t[8] >= 254.5f;
        uint flatColor = 0xFF000000u | ((uint)Clamp(t[5]) << 16) | ((uint)Clamp(t[6]) << 8) | (uint)Clamp(t[7]);

        uint[] texPx = tex != null ? tex.px : null;
        fixed (uint* tp = texPx)
        {
            for (int y = minY; y <= maxY; y++)
            {
                // only the part of this row that can be inside (+1 pixel slack;
                // the exact test is below)
                int xs = minX, xe = maxX;
                if (!Span(r0, e0dx, eps, minX, ref xs, ref xe) ||
                    !Span(r1, e1dx, eps, minX, ref xs, ref xe) ||
                    !Span(r2, e2dx, eps, minX, ref xs, ref xe) || xs > xe)
                {
                    r0 += e0dy; r1 += e1dy; r2 += e2dy;
                    continue;
                }
                float off = xs - minX;
                float a0 = r0 + e0dx * off, a1 = r1 + e1dx * off, a2 = r2 + e2dx * off;
                int row = y * width;
                for (int x = xs; x <= xe; x++, a0 += e0dx, a1 += e1dx, a2 += e2dx)
                {
                    if (a0 < -eps || a1 < -eps || a2 < -eps) continue;
                    float wz = a0 * w0 + a1 * w1 + a2 * w2; // 1/z here
                    int i = row + x;
                    if (mode == 2)
                    {
                        float d = dbuf[i];
                        if (d < 0) { if (wz * GROUND_BIAS < -d) continue; } // ground clearly in front
                        else if (wz * bias < d) continue; // something nearer is there
                    }
                    float keep = mode == 1 ? -wz : wz;

                    if (simple) { cbuf[i] = flatColor; if (mode != 0) dbuf[i] = keep; continue; }

                    float cr, cg, cb, ca;
                    float k0, k1, k2;
                    if (tp == null)
                    {
                        // no texture: colours mix straight across the screen (as
                        // the graphics card does it), no division per pixel
                        k0 = a0 * inv; k1 = a1 * inv; k2 = a2 * inv;
                    }
                    else
                    {
                        // perspective-correct mix of the three corners
                        float iw = 1f / wz;
                        k0 = a0 * w0 * iw; k1 = a1 * w1 * iw; k2 = a2 * w2 * iw;
                    }
                    if (flat) { cr = t[5]; cg = t[6]; cb = t[7]; ca = t[8]; }
                    else
                    {
                        cr = k0 * t[5] + k1 * t[14] + k2 * t[23];
                        cg = k0 * t[6] + k1 * t[15] + k2 * t[24];
                        cb = k0 * t[7] + k1 * t[16] + k2 * t[25];
                        ca = k0 * t[8] + k1 * t[17] + k2 * t[26];
                    }
                    if (tp != null)
                    {
                        float u = k0 * t[3] + k1 * t[12] + k2 * t[21];
                        float v = k0 * t[4] + k1 * t[13] + k2 * t[22];
                        int tw = tex.w, th = tex.h;
                        int tx = (int)(u * tw) % tw; if (tx < 0) tx += tw;
                        int ty = (int)(v * th) % th; if (ty < 0) ty += th;
                        uint p = tp[ty * tw + tx];
                        const float k = 1f / 255f;
                        cr *= ((p >> 16) & 255) * k;
                        cg *= ((p >> 8) & 255) * k;
                        cb *= (p & 255) * k;
                        ca *= (p >> 24) * k;
                    }
                    if (ca >= 254.5f)
                    {
                        cbuf[i] = 0xFF000000u | ((uint)Clamp(cr) << 16) | ((uint)Clamp(cg) << 8) | (uint)Clamp(cb);
                        if (mode != 0) dbuf[i] = keep;
                    }
                    else if (ca > 0.5f)
                    {
                        // see-through: mix over what is there, keep its depth
                        float al = ca / 255f;
                        uint d = cbuf[i];
                        if ((d >> 24) == 0)
                        {
                            // nothing of ours under it: stay see-through so
                            // SDL mixes it over the background
                            cbuf[i] = ((uint)Clamp(ca) << 24) | ((uint)Clamp(cr) << 16) | ((uint)Clamp(cg) << 8) | (uint)Clamp(cb);
                        }
                        else
                        {
                            float dr = (d >> 16) & 255, dg = (d >> 8) & 255, db = d & 255;
                            cbuf[i] = 0xFF000000u |
                                ((uint)Clamp(dr + (cr - dr) * al) << 16) |
                                ((uint)Clamp(dg + (cg - dg) * al) << 8) |
                                (uint)Clamp(db + (cb - db) * al);
                        }
                    }
                }
                r0 += e0dy; r1 += e1dy; r2 += e2dy;
            }
        }
    }

    // Narrows [xs, xe] to where r + step * (x - minX) >= -eps can hold.
    static bool Span(float r, float step, float eps, int minX, ref int xs, ref int xe)
    {
        if (step > 0)
        {
            float need = (-eps - r) / step; // x - minX >= need
            if (need > 0) xs = Math.Max(xs, minX + (int)Math.Ceiling(need) - 1);
        }
        else if (step < 0)
        {
            float limit = (-eps - r) / step; // x - minX <= limit
            if (limit < -1) return false;
            xe = Math.Min(xe, minX + (int)Math.Floor(limit) + 1);
        }
        else if (r < -eps) return false;
        return true;
    }

    static int Clamp(float v) { return v <= 0 ? 0 : (v >= 255 ? 255 : (int)v); }

    // ------------------------------------------------------------------ handing pointers to Lua

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate void StatsFn(int* triangles, double* ms);
    public static void Stats(int* triangles, double* ms)
    {
        *triangles = TrianglesLastFrame;
        *ms = MsLastFrame;
        MsLastFrame = 0;
    }

    static readonly List<Delegate> keepAlive = new List<Delegate>();

    /// The addresses of the C# functions Lua calls (begin, draw, finish,
    /// texture, stats), for LuaJIT FFI.
    public static long[] Pointers()
    {
        if (keepAlive.Count == 0)
        {
            keepAlive.Add((BeginFn)Begin);
            keepAlive.Add((DrawFn)Draw);
            keepAlive.Add((FinishFn)Finish);
            keepAlive.Add((TextureFn)SetTexture);
            keepAlive.Add((StatsFn)Stats);
            keepAlive.Add((WaitFn)Wait);
        }
        var result = new long[keepAlive.Count];
        for (int i = 0; i < result.Length; i++)
            result[i] = Marshal.GetFunctionPointerForDelegate(keepAlive[i]).ToInt64();
        return result;
    }

    /// For a game that loads this DLL itself (Mono on Mac, .NET on Windows):
    /// arg is the address (a number) of 7 int64 slots; we write the triangle
    /// size and the 6 function addresses there (begin, draw, finish, texture,
    /// stats, wait). Returns 1 when done.
    public static int NativeInit(string arg)
    {
        long* slots = (long*)long.Parse(arg);
        slots[0] = TRI_FLOATS;
        long[] p = Pointers();
        for (int i = 0; i < p.Length; i++) slots[i + 1] = p[i];
        return 1;
    }
}
