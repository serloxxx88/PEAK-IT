#include <flutter/runtime_effect.glsl>

// The input texture is the softly diffused scene, not the controls themselves.
uniform vec2 uSize;
uniform vec4 uBounds; // clip width, height, bottom gap, device pixel ratio
uniform vec2 uViewport; // physical display size before blur padding
uniform vec4 uRail;   // centre, half-width and radius relative to the clip
uniform vec4 uStrip;
uniform vec4 uSearch;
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
  // Impeller can pad the blurred texture past the physical viewport.
  // Position the lenses in scene pixels, sampling in texture pixels.
  vec2 viewport = min(uSize, uViewport);
  vec2 margin = (viewport - uBounds.xy) * 0.5;
  margin.y = min(margin.y, uBounds.z);
  vec2 local = pixel - vec2(margin.x, viewport.y - uBounds.y - margin.y);
  vec3 hit = lens(local,uRail);
  vec3 strip = lens(local,uStrip);
  vec3 search = lens(local,uSearch);
  if (strip.z < hit.z) hit = strip;
  if (search.z < hit.z) hit = search;
  float depth = -hit.z/uBounds.w;
  float rim=1.0-smoothstep(0.0,6.0,depth);
  float displacement = (2.0*rim + 1.5*rim*rim)*uBounds.w;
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
  float light=dot(hit.xy,vec2(-0.57,-0.82));
  float reflection=0.07*rim*rim*light*light;
  fragColor=vec4(clamp(colour + reflection * scene.a, vec3(0.0), vec3(scene.a)),scene.a);
}
