#include <flutter/runtime_effect.glsl>

uniform vec2 uCenter;
uniform vec2 uTurn; // cosine and sine of the rotation about Y
uniform float uRadius;
uniform sampler2D uIcon;
out vec4 fragColor;

void main() {
  // Intersect the camera ray with the front of the sphere.
  const float camera = 0.28; // sphere radius / camera distance
  const float focal = 0.96;  // sqrt(1 - camera^2)
  vec2 p = FlutterFragCoord().xy - uCenter;
  vec2 q = p / uRadius;
  float r2 = dot(q, q);
  float z = sqrt(max(0.0, 1.0 - r2));
  vec3 n = vec3(q * focal, z + camera) / (1.0 + camera * z);

  // Undo the rotation at each point, then read the original head-on SVG.
  // This preserves the centred icon exactly and curves both sides as it turns.
  n.xz = mat2(uTurn.x, uTurn.y, -uTurn.y, uTurn.x) * n.xz;
  vec2 uv = 0.5 + (uRadius / 48.0) * focal * n.xy / (1.0 - camera * n.z);
  float a = texture(uIcon, uv).a;
  // The sphere extends beyond the fixed 42 dp opening inside the glass.
  float depth = smoothstep(0.0, 0.13, 1.0 - uTurn.x);
  a *= 1.0 - smoothstep(mix(18.7, 10.0, depth), 21.0, length(p));
  fragColor = vec4(a);
}
