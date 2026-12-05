# Public server list setup (Supabase, free)

Do this once. It takes about 10 minutes.

## 1. Make a free Supabase project
1. Go to https://supabase.com and click **Start your project**.
2. Sign up (GitHub or email) and create a **new project**.
   - Name: anything (for example `lua3d-servers`).
   - Database password: make one up and keep it somewhere safe (the game does not need it).
   - Region: the one closest to you and your friends.
3. Wait until the project says it is ready.

## 2. Create the server list
1. In your project, open **SQL Editor** (left side) → **New query**.
2. Open the file `supabase_setup.sql` from the game folder, copy **everything**, paste it in.
3. Click **Run**. It should say "Success".

## 3. Connect the game
1. In Supabase open **Project Settings → API** (or the **Connect** button).
2. Copy the **Project URL** (looks like `https://abcdefghijkl.supabase.co`).
3. Copy the **anon / public** key (a long text starting with `eyJ`, or `sb_publishable_`).
4. Open `supabase_config.lua` in the game folder and paste them:

```lua
return {
  url = "https://abcdefghijkl.supabase.co",
  anonKey = "eyJ...your key...",
}
```

5. Save. That's it.

## Using it
- **Host:** Multiplayer → Host Game. Your server appears on the list while you host and disappears when you stop.
- **Join:** Multiplayer → Server List → click a server.
- **Your name:** Multiplayer page → click the name box, type, press Enter.
- **In game:** hold **Tab** to see the server and everyone's names.

## Good to know
- Only the person who created a server can change or remove it (each host has a secret in
  `player_settings.txt`; never share that file).
- Players see server **names**; the game uses the host's internet address behind the scenes to
  connect, so it can be read by anyone using the list.
- For friends on the internet, the host's router must forward **UDP 27015** (and on Mac, allow
  the game in the firewall: the Multiplayer page shows if it is allowed).
- The anon key is meant to be inside apps; the list only allows what `supabase_setup.sql` permits.
