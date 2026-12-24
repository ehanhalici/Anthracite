# Mimari ve geliştirme rehberleri

Bu belgeler güncel kaynak düzenini ve doğrulama sınırlarını açıklar.
Uygulanmış davranış, tasarım hedefi ve ölçüm sonucu birbirinin yerine kullanılmaz.

| Alan | Rehber | Kaynak |
|---|---|---|
| Genel tasarım | [Sistem tanımı](tanim.md) | [src](../src) |
| Belge / ayrıştırma | [AST](ast_sozdizim_agaci.md) | [data_ast](../src/data_ast) |
| Katlama | [Katlama modeli](katlama_ozelligi.md) | [folding](../src/data_ast/folding) |
| Çalışma alanı | [UI](ui_kullanici_arayuzu.md) | [ui_workspace](../src/ui_workspace) |
| Çizim | [Çizim motoru](cizim_motoru.md) | [gfx](../src/gfx), [gfx_gpu](../src/gfx_gpu), [gfx_gl](../src/gfx_gl) |
| Unicode | [Metin](metin_ve_unicode_motoru.md) | [data_text](../src/data_text) |
| Font / shaping | [Glif motoru](yazi_tipi_glif_motoru.md) | [data_font](../src/data_font) |
| Native entegrasyon | [Metin hattı](native-text-engine.md) | [native](../src/data_font/native) |
| Görseller | [Görsel motoru](gorsel_isleme_motoru.md) | [data_image](../src/data_image) |
| Pencere / olaylar | [Pencere](platform_ve_olay_dongusu.md) | [win](../src/win), [win_x11](../src/win_x11), [core_runtime](../src/core_runtime) |
| Bellek / FFI | [Güvenlik sınırları](bellek_ve_guvenlik_mimarisi.md) | [mem.sats](../src/mem.sats) |
| Dosya / ayarlar | [OS ve dosya sistemi](isletim_sistemi_ve_dosya_sistemi.md) | [os](../src/os) |
| Arama | [İndeksleme](arama_ve_indeksleme.md) | [search](../src/search) |

[Saf çekirdek ve kanıtlı aritmetik](saf_cekirdek.md) dönüşümün kararlarını, kurallarını,
araçlarını ve yöntemini tutar.
[Kod kuralları](skill.md), [ilerleme kaydı](refactoring_durumu.md) ve
[hata listesi](olasi_hatalar.md) çalışma sırasında birlikte güncellenir.
[Büyük belge performans raporu](performans_analizi.md) baseline, ölçüm yöntemi,
gömü/metin yerleşimi değişiklikleri ve kabul sonuçlarını tutar.
`.agents/rules` belirli bellek, sahiplik, önbellek ve karmaşıklık kurallarını taşır.
[Arama rehberi](arama_ve_indeksleme.md) literal sorgu/case politikası, ham metin
ömrü, kareler arası iş, gruplama ve sonuç sınırlarını açıklar; eski AST indeks
API'leri ile panelin varsayılan yolu birbirine karıştırılmamalıdır.

## Doğrulama

Önce `cmake --build build --target check-build --parallel "$(( $(nproc) / 2 ))"`, ardından CTest
çalıştırılır. `check` hedefi iki işlemi birleştirir. Grafik etiketli testler
X11/GLX ekranı ister; CPU paketini `ctest --test-dir build -LE graphics
--output-on-failure` ile ayrı çalıştırabilirsiniz.

Test sayısı CMake yapılandırmasındaki isteğe bağlı fontlara göre değişebilir.
Başlangıç ölçümü 77 testtir; güncel sonuç ve ortam ilerleme kaydında tutulur.
`--selftest` bütün alt selftest ve sağlık bayrakları başarılıysa `0`, bir denetim
başarısızsa `1` döndürür. Ekran açılamaması da normal başlatmada ve selftest'te
`1` üretir (BUG-001 çözüldü). Grafik CTest sarmalayıcısı çıkış koduna ek olarak
sonuç satırlarını denetler; ekransız hata yolu ayrı CPU testiyle sınanır.

## Sanitizer ve geçici sahiplik

Sızıntı denetimi için ayrı bir dizin kullanın:

```sh
cmake -S . -B build/sanitize -DCMAKE_BUILD_TYPE=RelWithDebInfo -DANTHRACITE_SANITIZERS=ON
cmake --build build/sanitize --target check-build --parallel "$(( $(nproc) / 2 ))"
ASAN_OPTIONS=detect_leaks=1 ctest --test-dir build/sanitize --output-on-failure -R '^(sfnt_conformance|component_conformance|native_text_analysis_conformance|anchor_contracts|native_graphics_contracts|font_temporary_ownership_type_error|editor_fsm_contracts|graphics_selftest|literal_search_contracts|search_results_contracts|search_geometry_contracts)$'
```

Grafik paketi için yine X11/GLX ekranı gerekir. `font_temporary_ownership_type_error`
altı geçici sonuç türünün tüketilmeden bırakılmasını derleme aşamasında reddeder.
GC'siz ATS yapısında yalnız `mem_live=0` sızıntısızlık kanıtı değildir; `datatype`
payload'ı otomatik bırakılmaz. Tek kullanımlı sonuçlar tüketilen lineer tür,
paylaşılan salt metadata ise düz kayıt olmalıdır. Kapsam ve sonuçlar
[bellek rehberinde](bellek_ve_guvenlik_mimarisi.md) ve
[çalışma kaydında](refactoring_durumu.md) tutulur.
