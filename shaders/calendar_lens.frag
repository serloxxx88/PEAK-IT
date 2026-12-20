#include <flutter/runtime_effect.glsl>

// One texture for the visible part of both months, before the glass highlights.
uniform vec2 uSize;
uniform sampler2D uCalendar;
out vec4 fragColor;

vec4 sampleGrid(vec2 pixel) {
  vec2 uv = pixel / uSize;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(uCalendar, uv);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 distanceToEdge = min(p, uSize - p);
  float band = min(uSize.x, uSize.y) * 0.041;
  if (min(distanceToEdge.x, distanceToEdge.y) >= band) {
    fragColor = sampleGrid(p);
    return;
  }
  vec2 rim = max(vec2(0.0), 1.0 - distanceToEdge / band);
  rim *= rim;

  // Compress the surface across the rolled edge and gently draw the ends
  // of the lines towards the centre along it. Both slopes reach zero inside.
  vec2 centre = 2.0 * p / uSize - 1.0;
  vec2 samplePoint = p - sign(centre) * distanceToEdge * rim
                       + centre * rim.yx * (0.32 * band);

  // Android can provide a nearest-neighbour sampler. Interpolate only inside
  // the bend so hairlines and moving numerals don't jump in whole pixels.
  vec2 texel = clamp(samplePoint - 0.5, vec2(0.0), uSize - 1.0);
  vec2 lo = floor(texel) + 0.5;
  vec2 hi = min(lo + 1.0, uSize - 0.5);
  vec2 f = fract(texel);
  vec4 a = mix(sampleGrid(lo), sampleGrid(vec2(hi.x, lo.y)), f.x);
  vec4 b = mix(sampleGrid(vec2(lo.x, hi.y)), sampleGrid(hi), f.x);
  fragColor = mix(a, b, f.y);
}
