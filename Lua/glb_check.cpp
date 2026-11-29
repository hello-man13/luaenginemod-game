#include <json-c/json.h>

#include <cmath>
#include <cstdint>
#include <cstring>
#include <fstream>
#include <iostream>
#include <limits>
#include <stdexcept>
#include <string>
#include <vector>

namespace {

constexpr std::uint32_t kGlbMagic = 0x46546c67;
constexpr std::uint32_t kJsonChunk = 0x4e4f534a;
constexpr std::uint32_t kBinChunk = 0x004e4942;

std::uint32_t readU32(const std::vector<unsigned char>& bytes, std::size_t offset) {
    if (offset > bytes.size() || bytes.size() - offset < 4) {
        throw std::runtime_error("unexpected end of GLB while reading a 32-bit value");
    }
    return static_cast<std::uint32_t>(bytes[offset]) |
           (static_cast<std::uint32_t>(bytes[offset + 1]) << 8) |
           (static_cast<std::uint32_t>(bytes[offset + 2]) << 16) |
           (static_cast<std::uint32_t>(bytes[offset + 3]) << 24);
}

std::int64_t integerProperty(json_object* object, const char* key, std::int64_t fallback = 0) {
    json_object* value = nullptr;
    if (!json_object_object_get_ex(object, key, &value)) {
        return fallback;
    }
    if (json_object_get_type(value) != json_type_int) {
        throw std::runtime_error(std::string("expected integer field: ") + key);
    }
    return json_object_get_int64(value);
}

json_object* requiredProperty(json_object* object, const char* key) {
    json_object* value = nullptr;
    if (!json_object_object_get_ex(object, key, &value)) {
        throw std::runtime_error(std::string("missing GLB field: ") + key);
    }
    return value;
}

json_object* arrayItem(json_object* array, std::size_t index, const char* name) {
    if (json_object_get_type(array) != json_type_array || index >= json_object_array_length(array)) {
        throw std::runtime_error(std::string("invalid GLB array: ") + name);
    }
    return json_object_array_get_idx(array, index);
}

float readFloatLE(const std::vector<unsigned char>& bytes, std::size_t offset) {
    const std::uint32_t bits = readU32(bytes, offset);
    float value = 0;
    std::memcpy(&value, &bits, sizeof(value));
    return value;
}

std::uint32_t readIndex(const std::vector<unsigned char>& bytes,
                        std::size_t offset,
                        std::int64_t componentType) {
    if (componentType == 5121) {
        if (offset >= bytes.size()) throw std::runtime_error("index data is truncated");
        return bytes[offset];
    }
    if (componentType == 5123) {
        if (offset > bytes.size() || bytes.size() - offset < 2) {
            throw std::runtime_error("index data is truncated");
        }
        return static_cast<std::uint32_t>(bytes[offset]) |
               (static_cast<std::uint32_t>(bytes[offset + 1]) << 8);
    }
    if (componentType == 5125) {
        return readU32(bytes, offset);
    }
    throw std::runtime_error("unsupported index component type");
}

struct View {
    std::size_t offset;
    std::size_t length;
    std::size_t stride;
};

View getView(json_object* document, std::int64_t viewIndex) {
    json_object* views = requiredProperty(document, "bufferViews");
    if (viewIndex < 0) throw std::runtime_error("negative bufferView index");
    json_object* view = arrayItem(views, static_cast<std::size_t>(viewIndex), "bufferViews");
    if (integerProperty(view, "buffer") != 0) {
        throw std::runtime_error("only the embedded GLB buffer is supported");
    }
    return {
        static_cast<std::size_t>(integerProperty(view, "byteOffset")),
        static_cast<std::size_t>(integerProperty(view, "byteLength")),
        static_cast<std::size_t>(integerProperty(view, "byteStride"))
    };
}

std::size_t checkedDataOffset(const View& view,
                              std::int64_t accessorOffset,
                              std::size_t count,
                              std::size_t stride,
                              std::size_t elementSize,
                              std::size_t binSize) {
    if (accessorOffset < 0 || static_cast<std::size_t>(accessorOffset) > view.length) {
        throw std::runtime_error("accessor offset exceeds its bufferView");
    }
    const auto relative = static_cast<std::size_t>(accessorOffset);
    if (count > 0 && (count - 1 > (std::numeric_limits<std::size_t>::max() - relative) / stride ||
                      (count - 1) * stride > view.length - relative ||
                      elementSize > view.length - relative - (count - 1) * stride)) {
        throw std::runtime_error("accessor data exceeds its bufferView");
    }
    const auto absolute = view.offset + relative;
    if (absolute > binSize || (count > 0 && elementSize + (count - 1) * stride > binSize - absolute)) {
        throw std::runtime_error("accessor data exceeds the GLB binary chunk");
    }
    return absolute;
}

}  // namespace

int main(int argc, char** argv) {
    try {
        if (argc != 2) {
            std::cerr << "Usage: glb_check <model.glb>\n";
            return 2;
        }

        std::ifstream input(argv[1], std::ios::binary);
        if (!input) throw std::runtime_error(std::string("cannot open: ") + argv[1]);
        const std::vector<unsigned char> bytes((std::istreambuf_iterator<char>(input)), {});
        if (bytes.size() < 12 || readU32(bytes, 0) != kGlbMagic) {
            throw std::runtime_error("not a GLB file (bad magic)");
        }
        if (readU32(bytes, 4) != 2) throw std::runtime_error("only GLB version 2 is supported");

        const std::size_t declaredLength = readU32(bytes, 8);
        if (declaredLength != bytes.size()) throw std::runtime_error("GLB length does not match the file size");

        std::string jsonText;
        std::vector<unsigned char> binary;
        for (std::size_t offset = 12; offset < declaredLength;) {
            if (declaredLength - offset < 8) throw std::runtime_error("truncated GLB chunk header");
            const std::size_t chunkLength = readU32(bytes, offset);
            const std::uint32_t chunkType = readU32(bytes, offset + 4);
            offset += 8;
            if (chunkLength > declaredLength - offset) throw std::runtime_error("truncated GLB chunk");

            if (chunkType == kJsonChunk) {
                jsonText.assign(reinterpret_cast<const char*>(bytes.data() + offset), chunkLength);
            } else if (chunkType == kBinChunk) {
                binary.assign(bytes.begin() + offset, bytes.begin() + offset + chunkLength);
            }
            offset += chunkLength;
        }
        if (jsonText.empty() || binary.empty()) throw std::runtime_error("GLB is missing its JSON or BIN chunk");

        json_tokener* tokener = json_tokener_new();
        json_object* document = json_tokener_parse_ex(tokener, jsonText.data(), static_cast<int>(jsonText.size()));
        const auto jsonError = json_tokener_get_error(tokener);
        json_tokener_free(tokener);
        if (jsonError != json_tokener_success || document == nullptr) {
            throw std::runtime_error("invalid JSON chunk in GLB");
        }

        try {
            json_object* asset = requiredProperty(document, "asset");
            json_object* assetVersion = requiredProperty(asset, "version");
            if (std::string(json_object_get_string(assetVersion)) != "2.0") {
                throw std::runtime_error("glTF asset version is not 2.0");
            }

            json_object* buffers = requiredProperty(document, "buffers");
            json_object* buffer = arrayItem(buffers, 0, "buffers");
            if (integerProperty(buffer, "byteLength") < 0 ||
                static_cast<std::size_t>(integerProperty(buffer, "byteLength")) > binary.size()) {
                throw std::runtime_error("declared buffer is larger than the BIN chunk");
            }

            json_object* meshes = requiredProperty(document, "meshes");
            json_object* accessors = requiredProperty(document, "accessors");
            std::size_t totalVertices = 0;
            std::size_t totalTriangles = 0;
            float minBounds[3] = {std::numeric_limits<float>::max(), std::numeric_limits<float>::max(), std::numeric_limits<float>::max()};
            float maxBounds[3] = {std::numeric_limits<float>::lowest(), std::numeric_limits<float>::lowest(), std::numeric_limits<float>::lowest()};

            const std::size_t meshCount = json_object_array_length(meshes);
            for (std::size_t meshIndex = 0; meshIndex < meshCount; ++meshIndex) {
                json_object* mesh = arrayItem(meshes, meshIndex, "meshes");
                json_object* primitives = requiredProperty(mesh, "primitives");
                for (std::size_t primitiveIndex = 0; primitiveIndex < json_object_array_length(primitives); ++primitiveIndex) {
                    json_object* primitive = arrayItem(primitives, primitiveIndex, "primitives");
                    if (integerProperty(primitive, "mode", 4) != 4) {
                        throw std::runtime_error("only triangle-list primitives are supported");
                    }

                    json_object* attributes = requiredProperty(primitive, "attributes");
                    const auto positionIndex = integerProperty(attributes, "POSITION", -1);
                    if (positionIndex < 0) throw std::runtime_error("primitive has no POSITION accessor");
                    json_object* position = arrayItem(accessors, static_cast<std::size_t>(positionIndex), "accessors");
                    if (integerProperty(position, "componentType") != 5126) {
                        throw std::runtime_error("POSITION accessor is not float32");
                    }
                    json_object* positionType = requiredProperty(position, "type");
                    if (std::string(json_object_get_string(positionType)) != "VEC3") {
                        throw std::runtime_error("POSITION accessor is not VEC3");
                    }
                    const auto vertexCount = static_cast<std::size_t>(integerProperty(position, "count"));
                    const View positionView = getView(document, integerProperty(position, "bufferView", -1));
                    const std::size_t positionStride = positionView.stride == 0 ? 12 : positionView.stride;
                    if (positionStride < 12) throw std::runtime_error("POSITION byteStride is too small");
                    const std::size_t positionOffset = checkedDataOffset(
                        positionView, integerProperty(position, "byteOffset"), vertexCount,
                        positionStride, 12, binary.size());

                    for (std::size_t vertex = 0; vertex < vertexCount; ++vertex) {
                        for (std::size_t axis = 0; axis < 3; ++axis) {
                            const float value = readFloatLE(binary, positionOffset + vertex * positionStride + axis * 4);
                            if (!std::isfinite(value)) throw std::runtime_error("non-finite vertex position");
                            minBounds[axis] = std::min(minBounds[axis], value);
                            maxBounds[axis] = std::max(maxBounds[axis], value);
                        }
                    }
                    totalVertices += vertexCount;

                    json_object* indicesValue = nullptr;
                    if (json_object_object_get_ex(primitive, "indices", &indicesValue)) {
                        const auto indexAccessorIndex = json_object_get_int64(indicesValue);
                        json_object* indices = arrayItem(accessors, static_cast<std::size_t>(indexAccessorIndex), "accessors");
                        const auto componentType = integerProperty(indices, "componentType");
                        const std::size_t componentSize = componentType == 5121 ? 1 : componentType == 5123 ? 2 : componentType == 5125 ? 4 : 0;
                        if (componentSize == 0) throw std::runtime_error("unsupported index component type");
                        const auto indexCount = static_cast<std::size_t>(integerProperty(indices, "count"));
                        const View indexView = getView(document, integerProperty(indices, "bufferView", -1));
                        const std::size_t indexStride = indexView.stride == 0 ? componentSize : indexView.stride;
                        if (indexStride < componentSize) throw std::runtime_error("index byteStride is too small");
                        const std::size_t indexOffset = checkedDataOffset(
                            indexView, integerProperty(indices, "byteOffset"), indexCount,
                            indexStride, componentSize, binary.size());
                        if (indexCount % 3 != 0) throw std::runtime_error("triangle index count is not divisible by three");
                        for (std::size_t index = 0; index < indexCount; ++index) {
                            const auto value = readIndex(binary, indexOffset + index * indexStride, componentType);
                            if (value >= vertexCount) throw std::runtime_error("mesh index references a missing vertex");
                        }
                        totalTriangles += indexCount / 3;
                    } else {
                        if (vertexCount % 3 != 0) throw std::runtime_error("non-indexed triangle vertex count is not divisible by three");
                        totalTriangles += vertexCount / 3;
                    }
                }
            }

            if (meshCount == 0 || totalVertices == 0 || totalTriangles == 0) {
                throw std::runtime_error("GLB contains no triangle geometry");
            }

            std::cout << "GLB OK: " << meshCount << " meshes, " << totalVertices
                      << " vertices, " << totalTriangles << " triangles\n"
                      << "Bounds: [" << minBounds[0] << ", " << minBounds[1] << ", " << minBounds[2]
                      << "] to [" << maxBounds[0] << ", " << maxBounds[1] << ", " << maxBounds[2] << "]\n";
        } catch (...) {
            json_object_put(document);
            throw;
        }
        json_object_put(document);
        return 0;
    } catch (const std::exception& error) {
        std::cerr << "GLB error: " << error.what() << '\n';
        return 1;
    }
}