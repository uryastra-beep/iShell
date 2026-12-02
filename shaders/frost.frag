#version 440

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    float strength;
    float band;
    vec2 size;
    vec2 origin;
    vec2 screen;
    vec2 stretch;
};

layout(binding = 1) uniform sampler2D src;

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

float roundedDistance(vec2 point, vec2 halfSize, float r)
{
    vec2 q = abs(point - halfSize) - (halfSize - vec2(r));
    return (length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0)) - r;
}

vec2 outwardAt(vec2 point, vec2 halfSize, float r)
{
    vec2 q = abs(point - halfSize) - (halfSize - vec2(r));
    vec2 outside = max(q, vec2(0.0));
    vec2 _122;
    if (length(outside) > 9.9999997473787516355514526367188e-05)
    {
        _122 = normalize(outside);
    }
    else
    {
        bvec2 _136 = bvec2(q.x > q.y);
        _122 = vec2(_136.x ? vec2(1.0, 0.0).x : vec2(0.0, 1.0).x, _136.y ? vec2(1.0, 0.0).y : vec2(0.0, 1.0).y);
    }
    vec2 n = _122;
    return n * sign((point - halfSize) + vec2(9.9999997473787516355514526367188e-05));
}

vec3 backdrop(vec2 localPoint)
{
    vec2 center = size * 0.5;
    vec2 pixel = (origin + center) + ((localPoint - center) * stretch);
    vec2 uv = pixel / max(screen, vec2(1.0));
    // A restrained 1.5-logical-pixel blur, applied only to refracted background.
    vec2 d1 = vec2(3.0) / max(screen, vec2(1.0));
    vec2 uvc = clamp(uv, vec2(0.0), vec2(1.0));
    vec3 softened = texture(src, uvc).rgb * 0.24;
    for (int i = 0; i < 8; i++)
    {
        float a = 0.7853982 * float(i);
        vec2 o = vec2(cos(a), sin(a)) * d1 * ((i & 1) == 0 ? 1.0 : 0.6);
        softened += texture(src, clamp(uv + o, vec2(0.0), vec2(1.0))).rgb * 0.095;
    }
    // iOS 26 look: slightly more vivid and a touch brighter behind the glass
    float l = dot(softened, vec3(0.299, 0.587, 0.114));
    softened = mix(vec3(l), softened, 1.22) * 1.04;
    return softened;
}

// Frosted glass: the backdrop blurred wide, clipped to the rounded rect. No lens, no rim light (tint is drawn in QML).
void main()
{
    vec2 p = qt_TexCoord0 * size;
    float d = roundedDistance(p, size * 0.5, radius);
    float cov = 1.0 - smoothstep(-0.7, 0.7, d);
    vec3 c = backdrop(p) * 0.15;
    for (int i = 0; i < 12; i++)
    {
        float a = 6.2831853 * float(i) / 12.0;
        vec2 dir = vec2(cos(a), sin(a));
        c += backdrop(p + dir * 14.0) * 0.0292;
        c += backdrop(p + dir * 34.0) * 0.0417;
    }
    fragColor = vec4(clamp(c, vec3(0.0), vec3(1.0)) * cov, cov) * qt_Opacity;
}
