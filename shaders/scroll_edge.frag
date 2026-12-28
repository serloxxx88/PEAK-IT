#include <flutter/runtime_effect.glsl>

// Only the scrolling foreground is in this texture. The dock is painted later.
uniform vec2 uSize;
uniform vec4 uEdge; // inset, soft lead, blur radius, curl height in pixels
uniform float uFade;
uniform sampler2D uContent;
out vec4 fragColor;

vec4 sampleAt(vec2 p) {
  vec2 uv = clamp(p / uSize, vec2(0.0), vec2(1.0));
  #ifdef IMPELLER_TARGET_OPENGLES
    uv.y = 1.0 - uv.y;
  #endif
  return texture(uContent, uv);
}

vec4 diffuse(vec2 p, float soft) {
  if (uEdge.z == 0.0) return sampleAt(p);
  // Distribute taps around a disc so thin glyphs don't leave repeated outlines.
  const mat2 turn = mat2(-0.73737, 0.67549, -0.67549, -0.73737);
  vec2 axis = vec2(soft * uEdge.z * 2.25, 0.0);
  vec4 c = vec4(0.0);
  for (int i = 0; i < 32; ++i) {
    float r2 = (float(i) + 0.5) / 32.0;
    c += sampleAt(p + axis * sqrt(r2)) * (1.0 - r2);
    axis = turn * axis;
  }
  return c * 0.0625;
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float bottom = uSize.y - p.y;
  float start = uEdge.x + uEdge.y;
  if (bottom >= start) {
    fragColor = sampleAt(p);
    return;
  }

  // The soft transition follows the buttons. The curve stays at the screen rim.
  float soft = 1.0 - smoothstep(uEdge.x - 0.5 * uEdge.y, start, bottom);
  // Sharp list text recedes smoothly behind the dock, without tinting the wallpaper.
  float visibility = mix(0.72, 0.82, min(bottom / uEdge.x, 1.0)) - 0.54 * uFade;
  float alpha = mix(1.0, visibility, soft);
  float light = 0.0;
  if (bottom < uEdge.w) {
    float t = 1.0 - bottom / uEdge.w;
    float scale = 1.0 - 0.26 * t * t;
    p.x = (p.x - 0.5 * uSize.x) / scale + 0.5 * uSize.x;
    p.y += 0.20 * uEdge.w * t * t * t;
    float side = min(p.x, uSize.x - p.x);
    alpha *= smoothstep(0.0, uEdge.w * 0.19, min(side, uSize.y - p.y));
    light = 0.085 * smoothstep(0.3, 0.78, t);
  }

  vec4 c = diffuse(p, soft);
  fragColor = vec4(mix(c.rgb, vec3(c.a), light), c.a) * alpha;
}
