# Çizim motoru

Programın gördüğü tek çizim yüzü [gfx.sats](../src/gfx/gfx.sats)'tır; çizimin sözcükleri (gölge, yer,
clip, renk kanalı) [draw_types.sats](../src/gfx/draw_types.sats)'tadır. Hangi arka ucun çizdiği derlemede
seçilir, çalışırken dal yoktur; arka uçların dosyalarını yalnız kendileri içe alır (M009).

| Dizin | İş |
|---|---|
| `src/gfx` | Ortak yüz ve saf sözcükler |
| `src/gfx_gpu` | Ekran kartıyla çizenlerin ortak yarısı: batch, clip, scissor kararı. Kartı [gpu_dev.sats](../src/gfx_gpu/gpu_dev.sats) yüzünden kullanır |
| `src/gfx_gl` | O yüzün OpenGL 3.3 karşılığı: [gl_device.dats](../src/gfx_gl/gl_device.dats), [gl_program.dats](../src/gfx_gl/gl_program.dats) (gölgelendiriciyi derleyip bağlar), [shader_sources.sats](../src/gfx_gl/shader_sources.sats), [gl.sats](../src/gfx_gl/gl.sats) (OpenGL çağrıları) |

Doku, tipli bir addır (`Tex`): `rend_tex_free` çizicinin kendisini ister, piksel yükleyen çağrılar
tamponun yettiğini kanıt olarak alır. Bırakılmayan doku çiziciyle birlikte gider. OpenGL bağlamı platform
katmanında oluşturulur.

## Gerçek arayüz ve kayıt düzeni

`rend_open`/`rend_close`, `rend_begin`, `rend_flush`, `rend_rect`, `rend_quad`,
`rend_quad_pixels`, `rend_clip_push`, `rend_clip_pop`, `rend_capture` ve
`rend_blur_rect` mevcut işlemlerdir. Doku yükleme/güncelleme/bırakma aynı
arayüzdeki `rend_tex_*` fonksiyonlarıyla yapılır.

[vertex_layout.hats](../src/gfx_gpu/vertex_layout.hats) vertex düzeninin
tek referansıdır: pozisyon için iki, renk için dört, doku koordinatı için iki
float. Böylece vertex sekiz float / 32 bayttır; attribute ofsetleri pozisyon,
renk ve doku alan sayılarından hesaplanır. Eski belgelerdeki X/Y/U/V/R/G/B/A
sıralaması gerçek attribute düzeniyle uyuşmuyordu.

## Yaşam döngüsü

Quad verileri batch tamponunda birikir; doku/çizim durumu değişimi veya doluluk
flush gerektirebilir. Bir belgenin tek draw call ile çizildiği garanti edilmez.
`Rend` yalnız yürürlükteki clip'i tutar, yığın yoktur: `rend_clip_push` istenen dikdörtgeni
ebeveynle kesiştirir (boş kesişim boş kalır), ebeveyni ve doğrusal `ClipOpen` iznini çağırana
döndürür; `rend_clip_pop` ikisini geri ister. Kapatılmayan push ve başka push'un ebeveyniyle pop
derlenmez (`clip_*_type_error`). `rend_begin` clip'i bütün pencereye alır.
Push/pop batch'i çizmez ve scissor'a dokunmaz: clip'in içindeki quad batch'e girer, dışındaki
atılır; yalnız clip kenarının kestiği quad scissor'ı taşır (`quad_room.hats`). Bekleyen quad'lardan
biri yeni scissor'da kesilecekse batch önce çizilir. Bir clip değişikliği en çok bir çizim çağrısı
eder, bekleyen quad yoksa hiç. Kenarları tam piksel olan tek renkli dikdörtgen clip'e burada
kesilir (`quad_trim`): kapladığı piksel aynıdır, scissor istemez.
Kırpmanın tek yolu bu arayüzdür. Düğüm/sekme
kendi clip'ini büyüterek üst panel alanını boyayamaz (BUG-019 çözüldü).
GL kaynakları sahibinin kapanışında bırakılır; `mem_live` GPU belleğini ölçmez.

Grafik selftest X11/GLX altında gerçek başlangıç/çizim/kapanış yolunu çalıştırır.
CPU testleri vertex alanlarının isimlendirilmesini tek başına ekran doğruluğu
kanıtı yapmaz. V-Sync, sürücü ve pencere sistemi davranışları ölçüm bağlamında değerlendirilir.
`native_graphics_contracts` ebeveyni büyütmeye çalışan çocuk, boş kesişim ve
pop sonrası geri yükleme durumlarını gerçek GPU piksel okumalarıyla denetler.
