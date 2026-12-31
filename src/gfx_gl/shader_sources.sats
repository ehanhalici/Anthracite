(* What the card runs, in what GLSL 3.30 and GLSL ES 3.00 share: one vertex shader and the fragment shader of each
   program of gfx_gl/gl_device.dats, each behind SHADER_START. The text goes to the driver as it stands here; a backslash at the end of a
   line only joins it to the next. *)

(* The language of the texts below. OpenGL ES has no exactness of its own for a float in a fragment. *)
#if defined(ANTHRACITE_WIN_ANDROID)
#then
macdef SHADER_START =
    "\
#version 300 es
precision highp float;
precision highp sampler2D;
"
#else
macdef SHADER_START = "#version 330 core\n"

#endif

(* A vertex of gfx_gpu/vertex_layout.hats, in pixels from the top left corner of a frame of u_view. *)
macdef VERTEX_SOURCE =
    "\
layout(location=0) in vec2 a_pos;
layout(location=1) in vec4 a_col;
layout(location=2) in vec2 a_uv;
uniform vec2 u_view;
out vec4 v_col;
out vec2 v_uv;
void main() {
  float x = a_pos.x / u_view.x * 2.0 - 1.0;
  float y = 1.0 - a_pos.y / u_view.y * 2.0;
  gl_Position = vec4(x, y, 0.0, 1.0);
  v_col = a_col;
  v_uv = a_uv;
}
"

(* Plain and textured quads; u_mode is a shade_code (gfx/draw_types.sats). A u below 0 marks a plain
   vertex, which may be in a textured batch (gfx_gpu/gpu_dev.sats gpu_draw). *)
macdef QUAD_SOURCE =
    "\
in vec4 v_col;
in vec2 v_uv;
uniform sampler2D u_tex;
uniform int u_mode;
out vec4 frag;
void main() {
  if (v_uv.x < -0.5) {
    frag = v_col;
  } else if (u_mode == 1) {
    float a = texture(u_tex, v_uv).r;
    frag = vec4(v_col.rgb, v_col.a * a);
  } else if (u_mode == 2) {
    frag = v_col * texture(u_tex, v_uv);
  } else {
    frag = v_col;
  }
}
"

(* The mean of 9 x 9 samples, u_pixel apart. *)
macdef BLUR_SOURCE =
    "\
in vec4 v_col;
in vec2 v_uv;
uniform sampler2D u_tex;
uniform vec2 u_pixel;
out vec4 frag;
void main() {
  vec4 sum = vec4(0.0);
  for (int y = -4; y <= 4; ++y) {
    for (int x = -4; x <= 4; ++x) {
      sum += texture(u_tex, v_uv + vec2(x, y) * u_pixel);
    }
  }
  frag = v_col * (sum / 81.0);
}
"

(* A rectangle of u_size with round corners (u_radii: top left, top right, bottom right, bottom left);
   u_params holds the width of its border, the softness of its edge and how wide a pixel of the screen is. *)
macdef ROUND_SOURCE =
    "\
in vec4 v_col;
in vec2 v_uv;
uniform vec2 u_size;
uniform vec4 u_radii;
uniform vec4 u_border_col;
uniform vec4 u_params;
out vec4 frag;
void main() {
  vec2 half_sz = 0.5 * u_size;
  vec2 p = v_uv - half_sz;
  float r_top = (p.x < 0.0) ? u_radii.x : u_radii.y;
  float r_bot = (p.x < 0.0) ? u_radii.w : u_radii.z;
  float rad = clamp((p.y < 0.0) ? r_top : r_bot, 0.0, min(half_sz.x, half_sz.y));
  vec2 q = abs(p) - (half_sz - vec2(rad));
  float sdf = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - rad;
  float soft = u_params.y;
  float edge = 0.5 * u_params.z;
  float outer_a = (soft <= 1.0) ? (1.0 - smoothstep(-edge, edge, sdf)) : \
(1.0 - smoothstep(-0.5 * soft, soft, sdf));
  float bth = u_params.x;
  if (bth > 0.0) {
    float inner_a = 1.0 - smoothstep(-bth - edge, -bth + edge, sdf);
    float ba = clamp(1.0 - inner_a, 0.0, 1.0) * u_border_col.a;
    float out_a = ba + v_col.a * (1.0 - ba);
    vec3 out_rgb = (out_a > 0.0001) ? \
((u_border_col.rgb * ba + v_col.rgb * v_col.a * (1.0 - ba)) / out_a) : vec3(0.0);
    frag = vec4(out_rgb, out_a * outer_a);
  } else {
    frag = vec4(v_col.rgb, v_col.a * outer_a);
  }
}
"
