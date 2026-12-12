#version 440
// Depth parallax: every pixel slides sideways in proportion to how near it is.
// Compile with:  /usr/lib64/qt6/bin/qsb --qt6 -o depth.frag.qsb depth.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 shift;     // camera offset, in texture units
    float pivot;    // depth that stays put: nearer things move one way, farther the other
};
layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D depthMap;

void main() {
    vec2 uv = qt_TexCoord0;
    vec2 p = uv;
    // a few fixed-point steps find the source pixel that lands here after sliding
    for (int i = 0; i < 5; ++i)
        p = uv - shift * (texture(depthMap, p).r - pivot);
    fragColor = texture(source, p) * qt_Opacity;
}
