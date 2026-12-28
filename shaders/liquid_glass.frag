#include <flutter/runtime_effect.glsl>

// Sample the scene before the controls are painted. Diffusion is optional.
uniform vec2 uSize;
uniform float uRatio;
uniform vec4 uRail;   // centre, half-width and radius in screen pixels
uniform vec4 uStrip;
uniform vec4 uSearch;
uniform float uClarity;
uniform sampler2D uTexture;
out vec4 fragColor;

vec3 lens(vec2 p, vec4 rect) {
  vec2 q = p - rect.xy;
  float segment = max(0.0,rect.z-rect.w);
  q.x -= clamp(q.x,-segment,segment);
  float d = length(q);
  return vec3(q / max(1.0,d),d-rect.w);
}

void main() {
  vec2 pixel = FlutterFragCoord().xy;
  vec3 hit = lens(pixel,uRail);
  vec3 strip = lens(pixel,uStrip);
  vec3 search = lens(pixel,uSearch);
  if (strip.z < hit.z) hit = strip;
  if (search.z < hit.z) hit = search;
  float depth = -hit.z/uRatio;
  float rim = smoothstep(-1.0, 0.0, depth) * (1.0 - smoothstep(0.0, 6.0, depth));
  float displacement = (2.0*rim + 1.5*rim*rim) * mix(1.0, 0.6, uClarity) * uRatio;
  vec2 uv=clamp((pixel-hit.xy*displacement)/uSize,vec2(0.0),vec2(1.0));
  #ifdef IMPELLER_TARGET_OPENGLES
    uv.y=1.0-uv.y;
  #endif
  vec4 scene=texture(uTexture,uv);
  // Preserve the local colour underneath instead of tinting the glass grey.
  float y=dot(scene.rgb,vec3(0.2126,0.7152,0.0722));
  // Compress bright type below the surface without losing dark detail.
  // Lift dark wallpaper detail while keeping bright backgrounds below white type.
  vec3 colour=mix(vec3(y),scene.rgb,1.42) * (1.75 / (1.0 + 4.65*y));
  colour = mix(colour, scene.rgb, uClarity);
  float light=dot(hit.xy,vec2(-0.57,-0.82));
  float reflection=0.07*rim*rim*light*light;
  fragColor=vec4(clamp(colour + reflection * scene.a, vec3(0.0), vec3(scene.a)),scene.a);
}
