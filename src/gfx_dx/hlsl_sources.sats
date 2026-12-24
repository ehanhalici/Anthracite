(* What the card runs, as the compiler of Direct3D takes it (HLSL, shader model 4): one vertex program and the pixel
   programs of gfx_dx/dx_build.dats. They compute what those of gfx_gl/shader_sources.sats do, step by step. A texture has
   one level, so it is sampled at level 0, which needs no neighbour pixel and may stand in a branch.

   The constants of each program lie where gfx_dx/dx_numbers.sats puts them. *)

(* A vertex of gfx_gpu/vertex_layout.hats, in pixels from the top left corner of a frame of view.

   Places are taken to the nearest 1 / 256 of a pixel, and a pixel is covered when its centre is. Of an edge that goes
   through the centres of a row of pixels Direct3D says that the row lies below it, OpenGL, whose rows go upwards, that
   it lies above it. So such an edge is moved down by the least there is, and the same rows are covered in both. *)
macdef VERTEX_SOURCE =
    "\
cbuffer Frame : register(b0) { float2 view; };
struct Varied { float4 at : SV_Position; float4 col : COLOR0; float2 uv : TEXCOORD0; };
Varied main(float2 pos : POSITION, float4 col : COLOR0, float2 uv : TEXCOORD0) {
  Varied v;
  float x = pos.x / view.x * 2.0 - 1.0;
  float steps = round(pos.y * 256.0);
  float down = (frac(steps / 256.0) == 0.5) ? (steps + 1.0) / 256.0 : pos.y;
  float y = 1.0 - down / view.y * 2.0;
  v.at = float4(x, y, 0.0, 1.0);
  v.col = col;
  v.uv = uv;
  return v;
}
"

(* Plain and textured quads; mode is a shade_code (gfx/draw_types.sats). A u below 0 marks a plain vertex, which may be
   in a textured batch (gfx_gpu/gpu_dev.sats gpu_draw). *)
macdef QUAD_SOURCE =
    "\
cbuffer Shade : register(b0) { int mode; };
Texture2D tex : register(t0);
SamplerState smp : register(s0);
float4 main(float4 at : SV_Position, float4 col : COLOR0, float2 uv : TEXCOORD0) : SV_Target {
  float4 frag = col;
  if (uv.x >= -0.5) {
    float4 texel = tex.SampleLevel(smp, uv, 0.0);
    if (mode == 1) {
      frag = float4(col.rgb, col.a * texel.r);
    } else if (mode == 2) {
      frag = col * texel;
    }
  }
  return frag;
}
"

(* The mean of 9 x 9 samples, apart from each other. *)
macdef BLUR_SOURCE =
    "\
cbuffer Blur : register(b1) { float2 apart; };
Texture2D tex : register(t0);
SamplerState smp : register(s0);
float4 main(float4 at : SV_Position, float4 col : COLOR0, float2 uv : TEXCOORD0) : SV_Target {
  float4 sum = float4(0.0, 0.0, 0.0, 0.0);
  for (int y = -4; y <= 4; ++y) {
    for (int x = -4; x <= 4; ++x) {
      sum += tex.SampleLevel(smp, uv + float2(x, y) * apart, 0.0);
    }
  }
  return col * (sum / 81.0);
}
"

(* A rectangle of size with round corners (radii: top left, top right, bottom right, bottom left); params holds the width
   of its border and the softness of its edge. *)
macdef ROUND_SOURCE =
    "\
cbuffer Round : register(b2) { float2 size; float2 params; float4 radii; float4 border; };
float4 main(float4 at : SV_Position, float4 col : COLOR0, float2 uv : TEXCOORD0) : SV_Target {
  float2 half_sz = 0.5 * size;
  float2 p = uv - half_sz;
  float r_top = (p.x < 0.0) ? radii.x : radii.y;
  float r_bot = (p.x < 0.0) ? radii.w : radii.z;
  float rad = clamp((p.y < 0.0) ? r_top : r_bot, 0.0, min(half_sz.x, half_sz.y));
  float2 q = abs(p) - (half_sz - float2(rad, rad));
  float sdf = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - rad;
  float soft = params.y;
  float outer_a = (soft <= 1.0) ? (1.0 - smoothstep(-0.5, 0.5, sdf)) : \
(1.0 - smoothstep(-0.5 * soft, soft, sdf));
  float bth = params.x;
  float4 frag = float4(col.rgb, col.a * outer_a);
  if (bth > 0.0) {
    float inner_a = 1.0 - smoothstep(-bth - 0.5, -bth + 0.5, sdf);
    float ba = clamp(1.0 - inner_a, 0.0, 1.0) * border.a;
    float out_a = ba + col.a * (1.0 - ba);
    float3 out_rgb = float3(0.0, 0.0, 0.0);
    if (out_a > 0.0001) {
      out_rgb = (border.rgb * ba + col.rgb * col.a * (1.0 - ba)) / out_a;
    }
    frag = float4(out_rgb, out_a * outer_a);
  }
  return frag;
}
"
