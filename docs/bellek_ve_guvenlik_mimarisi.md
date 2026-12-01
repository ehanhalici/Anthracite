# Bellek sahipliği ve güven sınırları

[mem.sats](../src/mem.sats) soyut doğrusal `Buf` arayüzünü;
[mem.dats](../src/mem.dats) kapasitesi statik indeksli `arrayptr` temsilini taşır.
Her kapasite ve uzunluk bir boyuttur (`Sz`, ≤ 2^30−1 = `SZ_MAX`,
[foundation/arith.sats](../src/foundation/arith.sats)): `buf_cap`, `buf_len`, `bufn_capacity`,
`bufn_len`, `buf_index_*` ve `bufn_reserve` sonuçları bunu tipte söyler, çağıran iki uzunluğu
taşma sınaması olmadan toplar. `mem.dats` kanıtlı aritmetikle derlenir
(`foundation/arith_strict.hats`). `SZ_MAX`'ı aşan bir istek (ayırma, büyütme, ekleme, tipli
dizi) `mem.dats`'ta tek yerde (`capacity_refused`) reddedilir:
`event=mem_capacity status=failed requested=<bayt> limit=1073741823` stderr'e yazılır ve süreç
bellek tükenmesindeki gibi durur. Parametre tipleri (`bufn_make`, `bufn_reserve`, `buf_extend`,
`buf_append`) henüz sınır istemez; çağıranlar tiplendikçe sıkılaşır.

## Birimler ve erişim

`buf_get`/`buf_set` bayt indeksi, `buf_get32`/`buf_set32` 32 bit kelime indeksi
alır. Kelime i, bayt `WORD32_BYTES*i` konumundadır. K alanlı kayıtta N'inci
kaydın F alanı kelime `N*K+F` olur. [Ortak birimler](../src/foundation/units.hats)
statik ifadelerde de kullanılan temsil sabitlerini tanımlar.

Kelime erişiminde negatif indeks ve kelimeden küçük kapasite reddedilir;
çarpımdan önce `i <= (capacity-WORD32_BYTES)/WORD32_BYTES` kontrolü yapılır.
ATS ve C ABI sarmalayıcıları aynı taşmasız reddetme politikasını kullanır.
`word_boundary_contracts` bunu `-fno-wrapv` ve UBSan altında sınar.
Kanıtlı aralık kopyaları (`bufn_copy`, `bufn_move`, `buf_append_range`) kaynak ve hedef
aralığını tipte ister (`o + k <= kapasite`, `BufN(n)` üzerinde): çalışma zamanı aralık
denetimi, ret yolu ve sessiz kırpma yoktur; baytlar tek `memmove` ile taşınır, aralıklar
çakışabilir. `buf_clone` bunu kullanır. Eski kopyalar (`buf_append_at`, `buf_copy_range`,
`buf_move_within`, `buf_copy_to_ptr`) ofsetleri henüz tiplenmemiş çağıranlar için durur
(ATS034 modül başına sayar, yalnız iner). Onlarda ofset kapasiteye kadar doğrulandıktan sonra
kalan kapasiteyle uzunluk karşılaştırılır; taşabilecek `offset+length` hesaplanmaz.
`copy_boundary_contracts` C ABI sınırını UBSan ve aralık matrisiyle sınar.

Mevcut erişim yordamları kapasite dışındaki bazı okumalar için sıfır döndürür,
bazı yazmaları yok sayar. Sessiz varsayımlarla iş mantığı kurulmaz; arayüzün
gerçek denetim politikası kaynak üzerinden değerlendirilir.

`buf_zero` kapasiteyi sıfırlar ve mantıksal uzunluğu sıfıra çeker. Geçerli
sıfırlanmış kayıt için `buf_ensure`, `buf_zero`, `buf_set_len` sırası kullanılır.
`!Buf` ödünçtür; `Buf` alan tüketici sahipliği devralır ve bırakır veya aktarır.

## Airlock ve sonlanma

[airlock.sats](../src/airlock.sats) `airlock_pos` ve `airlock_i32` imzalarını sunar
(`airlock_nat` silindi: doğal sayı çalışma zamanında daraltılmaz, indeks taşınır ya da
`Option` döndüren bir ayrıştırıcıdan geçer); indeks denetimi kapısı (`airlock_below`/`airlock_word`/`airlock_span`) yoktur, her indeks tiple kanıtlanır.
[C sınırı](../src/airlock.cats) çalışma zamanı denetimini yapar. Özyineleme yakıtı
yoktur; azalan metrik sonlanmayı doğrular. Dış verinin kendi ölçüsü olmayan yürüyüşleri
(döngü kurabilen ofset zinciri, sınırsız iç içelik) tek yerden,
[foundation/budget.sats](../src/foundation/budget.sats) iş bütçesiyle sınırlanır: `Budget(n)`
kutusuz tek bir `int`'tir ve yürüyüşün sonlanma metriğidir; harcama tipte `n > 0` ister,
tükenme `BudgetExhausted` olarak tipli döner ve yürüyüş onu kendi ret sebebine çevirir;
gerçek stack boyutu ve algoritmik sonuç için ayrı değerlendirme gerekir.

## Doğrulama

`core_contracts` bayt sırasını, işaretli kelimeyi, büyüme/sıfırlama yaşam
döngüsünü ve tahsis öncesi/sonrası sayacı sınar. `airlock_conformance` ve
taşma testleri sınır davranışlarını; negatif tip testleri sahiplik/aşama/alan
ihlallerini kontrol eder.

`mem_live()` sayaca kaydedilen tampon kapasitesini ve tipli dizileri ölçer. Tipli diziler
(`arrayptr`) yalnız `mem` yüzünden ayrılır, büyütülür ve bırakılır (`mem_array_make_elt`,
`mem_array_make_range`, `mem_array_make_list_vt`, `mem_array_ptr_alloc`, `mem_array_grow`,
`mem_array_free`, `mem_array_ptr_free`; şablonlar [mem_array.hats](../src/mem_array.hats)):
ayırma `n * sizeof(eleman)` baytı ayıran iş parçacığına yazar, bırakma aynı baytı geri alır.
Bayt sayısı taşan bir çarpım kurulmadan kabul edilir: `n` önce `SZ_MAX / sizeof(eleman)` ile
karşılaştırılır, alınan çarpım en çok `SZ_MAX`'tır (her `n` ve eleman boyu için işaretsiz
sarma yok). Eleman sayısının kendisi tipte henüz sınırlı değildir: `n <= SZ_MAX` istemek bugün
42 çağıran birimi bozar; çağıranlar tiplendikçe sıkılaşır.
Bırakma dizinin kendi statik boyutundaki sayıyı ister; dizi doğrusal olduğundan bırakmayı
unutan kod derlenmez (`mem_array_leak_type_error`). Sayım `mem_array_contracts` ile sınanır;
`mem_capacity_abort` `SZ_MAX`'ı aşan isteğin durdurulduğunu gösterir. C çalışma
zamanı, X11 ve GPU kaynakları ile kutulu ATS kurucuları kapsam dışındadır. Başlangıç grafik selftest'inde
gözlenen `1530113` bayt, bazı sahipler açıkken alınan tarihsel referanstır.
Grafik selftest ayrıca platform açıkken renderer öncesi ve renderer kapandıktan
sonraki sayacı karşılaştırır; `memory_ok=1` izlenen tamponların bu sınırda
başlangıç değerine döndüğünü gösterir, tüm sistem tahsisleri için ispat değildir.

`ATS_MEMALLOC_LIBC` yapısında payload'lı nonlinear `datatype` ve `Option`
kutuları otomatik bırakılmaz. Geçici metin/SFNT/compound/feature sonuçları
lineerleştirildi; salt cmap, font metadata, paint/hit ve konumlandırma modu
kayıtları tahsissizdir. Tek kullanımlı metrik ve gezinme sonuçları `Option_vt`
olarak tüketilir. Test fixture'larının listeleri de sızıntı denetiminde kapsam
içindedir. `font_temporary_ownership_type_error` altı sonuç türünü bırakma
girişimini reddeder; bunun yanında gerçek yaşam döngüsü LSan ile sınanır.

`EditorState` ve `EditorAction` da nullary etiket + düz payload kaydıdır;
geçiş başına sahipliği belirsiz kutu üretilmez. FSM'nin bağımsız matris testi
ve tam uygulama `graphics_selftest` koşusu sızıntı denetimine birlikte alınır.
İşlevsel geçiş tablosunun ve `mem_live` dengesinin tek başına başarılı olması,
önceki kutulu temsildeki sızıntıyı yakalamıyordu (BUG-036).
