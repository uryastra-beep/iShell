#version 440

// Crops the part of a screen capture that lies under a panel (plus the margin the Liquid Glass wants): rect = (x, y, w, h) in 0..1 of the capture.
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 rect;
};
layout(binding = 1) uniform sampler2D src;
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

void main()
{
    vec2 uv = clamp(rect.xy + qt_TexCoord0 * rect.zw, vec2(0.0), vec2(1.0));
    fragColor = vec4(texture(src, uv).rgb, 1.0) * qt_Opacity;
}
