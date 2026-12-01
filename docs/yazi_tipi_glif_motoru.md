# Font, OpenType ve glif motoru

[data_font](../src/data_font) font dosyalarının doğrulanması, shaping,
rasterizasyon ve atlas sahipliğini yönetir. HarfBuzz/FreeType çağrısı yerine
projenin ATS uygulamaları kullanılır; FFI ve GPU sınırları ayrıca değerlendirilir.

## Gruplar

- [sfnt](../src/data_font/sfnt): tablo dizini, metrikler ve cmap doğrulaması.
  Dört baytlık tablo etiketleri okunabilir ASCII etiketlerinden üretilir.
- [opentype](../src/data_font/opentype): tablo/layout/context, GSUB, GPOS,
  GDEF, coverage ve lookup grupları; biçim doğrulama ve uygulama ayrıdır.
- [glyph](../src/data_font/glyph): koşular, seçim/geçişler, bağlam,
  ikame, konumlandırma ve ortak glif işlemleri.
- [native](../src/data_font/native): shape/text servisleri ve doğrusal cache sahipliği.
- [text](../src/data_font/text): span ve koşu geometrisi/ölçümü.
- [raster](../src/data_font/raster), [atlas](../src/data_font/atlas),
  [resources](../src/data_font/resources): outline/piksel üretimi, önbellek ve Font sahibi.
- [legacy](../src/data_font/legacy): mevcut uyumluluk/C köprüleri; saf ATS
  ispat kapsamındaymış gibi belgelenmez.

## Temel arayüz

[font.sats](../src/data_font/resources/font.sats) `font_open`/`font_free`,
`font_use_file`, `font_use_fallback_file`, `font_set_px`, `font_glyph`,
`font_draw_buf` ve `font_width_buf` işlemlerini sunar. `gmet` mevcut metrik
kaydıdır; belgede yeni bir `GlyphMetric` uygulaması varmış gibi gösterilmez.

`GlyphRun(phase)` gibi indeksli tipler ikame/konumlandırma/dondurma sırasını
denetler. Özel sahiplik sözleşmeleri ilgili grupların `private` bölümündedir.
`Font` temsili ve özel uygulama grupları aynı çeviri biriminde kalır.

GC'siz metadata/sonuç politikası: `SfntInfo` ve cmap, Font'un birincil/fallback
slotlarında düz `SfntMetadata` kayıtlarıyla saklanır; aynı kaydı kopyalamak
sahiplik veya tahsis üretmez. SFNT ayrıştırma/tablo, compound glif ve metin
servisi sonuçları lineerdir ve eşleşirken tüketilir. OpenType feature parametreleri
doğrulamadan sonra `ot_feature_params_dispose` ile bırakılır. Paint/hit/graph
istekleri düz kayıttır; kare/glif başına GC'siz kutu biriktirmez.

## Emoji yüzü ve silen lookup'lar

Emoji yedek yüzü ([Noto Emoji](../vendor/fonts/noto-emoji/SOURCE.md)) yerleşim
tablolarıyla yüklenir: `DFLT` altındaki `ccmp` ligatürleri ten tonu
değiştiricisini (U+1F3FB–1F3FF) tabanla, ZWJ dizilerini (ör. 👨‍👩‍👧) tek glife
katlar; değiştirici ayrı bir tam genişlikte renk örneği (kutu) olarak çizilmez.
Yazı tipinin bir Multiple (GSUB 2) lookup'ı boş diziler taşır: OpenType bunu yasaklar,
HarfBuzz silme olarak uygular, koşu motorunda silme yoktur. Alt tablo okuyucusu boş
diziyi yine reddeder (`GsubMultiple`). Grafik ayrıştırıcısı (`ot_multiple_lookup_parse`)
reddedilen bir Multiple lookup'ı boş dizilere izin veren `GsubDeletion` alanında
(öteki bütün denetimler, sınırlar ve `OT_WORK_BUDGET` aynı) bir kez daha okur.
Temiz okunursa lookup alt tablosuz tutulur: hiçbir glife eşleşmez, öteki lookup'lar
çalışır, `event=gsub_multiple status=inert reason=deleting_sequence
fallback=lookup_without_subtables` yazılır. Başka her bozukluk eskisi gibi bütün
GSUB'ı reddeder. Bilinen sınır: Noto Emoji'de silen lookup yalnız bayrak dizilerinde
çağrılır (bilinmeyen bölge göstergesi çifti, etiket dizisinden sonraki bölge harfi);
bunlarda silinmesi gereken bölge harfi glifi görünür kalır. Sözleşme testi:
`emoji_cluster_contracts`.

## Testler

[Font testleri](../tests/font) SFNT/cmap/compound glif, OpenType tabloları,
GSUB/GPOS, koşu/faz, sahiplik, native hat ve atlas davranışlarını kapsar.
Negatif derleme testleri [contracts](../tests/contracts) altındadır.
Gerçek font testleri ilgili CMake font yolları sağlandığında kaydedilir;
sentetik fixture testleri bunlardan ayrıdır. Grafik selftest ayrıca X11/GLX ister.

## Açık konular (2026-12-01)

- **İbranice yedek yazı yüzü yok.** Depoya yeni bir yüz eklemek ya da simge yüzünü değiştirmek
  kullanıcı kararıdır; o zamana kadar `ANTHRACITE_SYMBOL_FONT` ile İbranice içeren bir yüz
  verilebilir. Ayrıca betik OpenType'ta `hebr` yerine `grek` etiketine eşli
  (`native_shape_script.dats`), bu yüzden yüzün `hebr` altındaki işaret (niqqud) konumlandırması
  uygulanmaz. Düzeltme kod karmaşıklaşmasın diye kullanıcı kararıyla yapılmadı.
- **Devanagari.** Yalnız yüz yetmez: Indic shaping (hece makinesi, yeniden sıralama, glif başına
  özellik maskeleri) yok. Shaper olmadan yüz eklemek yanlış sıralı metin üretir.
- **Renkli emoji yok.** COLR/CPAL, CBDT/CBLC, sbix, SVG ayrıştırıcısı yok; emoji tek renk çizilir.
- **Kalan `~1` nöbetçileri** (glif kodunda 174) aralık tipiyle taşınıyor; kayda çevirmek maliyet
  ekler, yapılmadı.
- **GPOS haritası ve CFF'de kalan çalışma zamanı denetimleri** (frame/stack indekslemesi, CFF
  bağlamının görüntü uzunluğuna bağlanması, `sz*k` lemması) ispata çevrilmedi: kazanç birkaç
  karşılaştırma, değişiklik büyük.
