# Native metin hattı ve uygulama entegrasyonu

Uygulama başlangıcında [text_engine_startup](../src/core_runtime/text_engine_startup.dats)
veriyi ve fontları yükler. Ortam yolları [şablonda](../src/core_runtime/text_engine_paths.dats.in)
tanımlıdır: `ANTHRACITE_TEXT_DATA`, `ANTHRACITE_UNICODE_SOURCE`, `ANTHRACITE_ARABIC_FONT`,
`ANTHRACITE_SYMBOL_FONT`, `ANTHRACITE_EMOJI_FONT`. Birincil font bir ayar değildir: her zaman
derleme sırasında `vendor/fonts/ibm-plex-mono` altından çalıştırılabilir dosyaya gömülen
`embedded:IBMPlexMono-Regular` yüzüdür ([EmbeddedFonts.cmake](../cmake/EmbeddedFonts.cmake));
yalnız o yüklenemezse fontconfig'in eş aralıklı yüzü kullanılır. Yapılandırmada kalmış eski bir
`"font_path"` anahtarı okunmaz. `embedded:<ad>` başvurusu dosya yolunun kabul edildiği her yerde
(işçi thread'ler dahil) geçerlidir.

Gömülü birincil yüzle birlikte üç biçem yüzü yüklenir (`FaceStyle`, `StyleFace`): kalın
(`**...**`) SemiBold, vurgu (`*...*`) Light Italic, Markdown işaretleri ve üstü çizili metin
(`~~...~~`) Light yüzüyle çizilir; tamamlanmış görev metni normal kalır. Biçimlendirme ve satır
düzeni her zaman Regular yüzü okur: biçimli bir glif yalnız çizimde aynı glif kimliğiyle biçem
yüzünden alınır, ilerlemesi değişmez, glif önbelleğinde ve atlasta kendi hücresi vardır. Biçem
yüzü olmayan yüzlerde (Arapça, sembol, emoji ya da fontconfig birincil yüzü) kalın glif yapay
kalınlaştırmayla çizilir, eğik ve ince glif normal glifin kendisidir. İşçi thread'ler yalnız
biçimlendirip satır kırdığından biçem yüzü yüklemez.

## Paylaşılan hat

[Native text](../src/data_font/native/text) kaynak analizi, script/bidi
bağlamı, kapsama ve shaping orkestrasyonunu;
[native shape](../src/data_font/native/shape) dönüşüm planı/çıktılarını taşır.
Metin/Unicode, OpenType ve glif modülleri bu CPU hattında birleşir.

`native_text_engine` nesne hedefi uygulama ile uyumluluk yürütücülerince
paylaşılır. UI/OS/GPU tarafı `anthracite_host` nesnelerinde tutulur; testler kendi
giriş noktalarını sağlar. Test fixture'ları üretim CPU motoruna eklenmez.

## Ekran koordinatları

[visual](../src/ui_workspace/visual) ve [belge yerleşimi](../src/data_ast/layout)
sarılmış satırları, kaynak/görsel ofset dönüşümünü, hit-test ve dikey navigasyonu
paylaşır. Katlama görünürlüğü görsel izdüşüm öncesi güncellenir; önbellek anahtarı
belge ve font/geometri sürümlerini kapsar.

Paragraf analizi (`font_text_paragraph_analysis`) VisualRows'a aittir.
`font_text_line_plan`, EGC hizalı `native_text_analysis_window` ile normalize
scalar'ları ve çözülmüş paragraf bidi/script bağlamını devralır; satır için
UBA'yı bağımsız AutoLtr olarak başlatmaz. L1/reset ve görsel sıra satırda,
Arapça joining ise gerçek satır kenarlarında uygulanır. Orijinal UTF8 uzunluğu
açık metadata'dır; yeniden sıralanmış son combining mark'ın son ofsetinden
türetilmez. Kaynak aralığı dışında kalan embed satırları analiz/shape edilmez.

Küme advance prefix'i kırılma adaylarını ölçer; seçilmiş gerçek satırın kesin
planı görünümün 128 yuvalı sahipli plan cache'ine aktarılır. Boyama, caret,
hit-test ve seçim aynı planı kullanır. Font token değişimi/yuva tahliyesi/view
kapanışı eski planı bırakır; bağımsız Font ölçüm cache'i tahliyesi planı bozmaz.

`native_text_assets_conformance`, `native_text_analysis_conformance`,
`native_text_shape_conformance`, `source_edit_conformance` ve font paketleri
bu katmanları doğrular. Üretimde hazır olma ve performans, yalnız test sayısına
veya eski bir ölçüme bakılarak garanti edilmez. Güncel sonuçlar çalışma kaydındadır.
