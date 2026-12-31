# Saf çekirdek: kararlar, kurallar, araçlar ve kalıplar

Saf çekirdek ve kanıtlı aritmetik dönüşümünün başvuru belgesi. Dönüşüm sürerken gereken değişmez
bilgiyi tutar. Güncel sayılar her zaman `tools/lint/ats_purity.toml` ve `tools/lint/c_arith.toml`
tablolarındadır. Kalan iş listesi izlenmeyen `docs/kalan_isler.md` dosyasındadır; o dosyada yalnız
kalan iş durur, biten madde silinir.

## 1. Hedef

Dış dünyayla ilgili ve hataya yol açabilecek her şey tek bir etki katmanında durur. Geri kalan her şey
saf ve tipte kanıtlıdır.

- **Saf çekirdek:**
  - Günlük basmaz, saat okumaz, sayaç artırmaz, çizmez.
  - Reddi veri olarak döndürür; günlüğü yalnız kabuk basar.
- **Aritmetik:**
  - Tipte kanıtlanır: her `+ - * / %`, sonucun 32 bit `int`'e sığdığını kısıt olarak taşır.
  - Çalışırken taşma sınaması kalmaz.
- **Dış veri bir kez ayrıştırılır:**
  - Sonuç ya kanıt taşıyan bir tip ya da red verisidir.
  - İçeride şunlar olmaz: yeniden denetim, "olamaz" dalı, tipi unutup geri kazanma (`airlock_int`).
- **Kanıtlanamayan varsayımlar:** Her biri adıyla tek listede durur: `tools/lint/tcb.toml`.
- **Bitiş ölçütü:** Sayaç tablolarının `src/` altında 0 olması. Yalnız A8 kabuğunda adı konmuş etki ve
  dış veri kapıları kalır.

## 2. Alınmış kararlar (değiştirilmez; değişecekse kullanıcıya sorulur)

| Konu | Karar |
|---|---|
| Aritmetik | Her işlem tipte kanıtlanır, yalnız indeks ve boyut değil. |
| Etki biçimi | Çekirdek veri döndürür. Kapanışlı ya da kutulu monad tipi ve yeni yetki türü (absview) yoktur. Günlük için `Ingress`/`WorkerIngress` kullanılır. |
| Sınamasız bağlama | Kanıtlı işlemler `src/airlock.sats` üzerinden prelude'un sınamasız int32 makrolarına (`mac#atspre_g0int_*_int32`) bağlıdır. `checked_int.cats` A9'da silindi (2026-12-19). |
| Ürün sınırları | Metin en çok 2^30−1 bayt (depolama sınırı; 2026-12-07 kararı, 512 MiB'ın yerine), 2^30 satır. BMP piksel ofseti en çok 1 GiB, görüntü kenarı en çok 8192. `Buf` uzunluk ve kapasitesi ≤ `SZ_MAX` = 2^30−1. Aşan girdi girişte görünür biçimde reddedilir. Kapasite aşımı süreci sonlandırır (bellek tükenmesiyle aynı). |
| Etki açıklamaları | Saf fonksiyonlarda `:<>` zorunludur; dizin dizin aşamalı uygulanır. |
| Tipli diziler | `arrayptr` depoları `mem_array_*` yüzünden geçer; `mem_live`, `alloc_calls` ve `alloc_bytes` sayımına girer (2026-12-09). Prelude `arrayptr_*` depolama çağrısı `src/mem_array.hats` ve `src/mem.dats` dışında yasaktır (ATS037); öğe erişimi serbesttir. |
| Perf bütçeleri | Ölçülenin ~%10 üstü. Yalnız kullanıcı onayıyla yükselir; her istisna §9'da kayıtlıdır. Güncel sınırlar: ilk karede `alloc_calls` 3700, `heap_allocs` 15700, `gl_flush_calls` 6; `warm_scroll_wheel` p95 için `alloc_calls` 290, `heap_allocs` 320; `warm_idle` `heap_allocs` 0. |
| Derleme denetimleri | `src/airlock.cats` şunları `_Static_assert` ile denetler: `int` 32 bit ikiye tümleyendir, `atstype_int32` tam olarak `int`'tir, `long long` 64 bittir, konak küçük-endiandır. |
| Release bayrağı | `-falign-functions=64`. |
| Lint açığı düzeltmeleri | Kural gerçekten eksik sayıyorsa düzeltilir. Tablo yalnız ATS035'in "yeniden dondurma" yoluyla büyür (§7). |
| Kapsam dışı | Latin ve Arapça dışındaki betikler ve renkli emoji. Bunlar önerilmez, yapılmaz. |
| Yeni C sınırı güveni | Yoktur (2026-12-07). Reddedilenler: `font_registry_load` dönüşünün `nat` olması, `arith_ndiv` dönüşünün `r <= a` olması, `c_strlen` sonucunun ≤ `SZ_MAX` olması. Bunlara bağlı dallar, günlükler ve denetimli aritmetik yerinde kalır. |
| CBMC | Kullanılmaz. |
| Yazı tipi | Tek ve gömülü yazı tipi: IBM Plex Mono 2.3, Google Fonts TrueType (2026-12-11). Dosyalar `vendor/fonts/ibm-plex-mono` altında, SHA-256 değerleri sabitli. Kullanım: Regular birincil yüz; SemiBold kalın; Light Italic vurgu; Light Markdown işaretleri ve üstü çizili metin. Ayarlarda yazı tipi seçimi yoktur ve `fonts/` dizinine bağımlılık eklenmez. Şekillendirme ve yerleşim Regular yüzde yapılır; biçem yüzü aynı glif kimliğiyle yalnız çizimde kullanılır. Biçem yüzü olmayan yedek yüzlerde (Arapça, sembol, emoji) kalın glif yapay anahat kalınlaştırmasıyla (`font_embolden.dats`) çizilir. |
| Ortaklaştırma | Yalnız aynı işi aynı mantıkla yapan kopyalar birleştirilir. Tek bir taban kalır; çağıran onu veriyle (kayıt ya da datatype) özelleştirir, bool bayrakla değil. Ayrı kalanlar §10'da listelidir. |

## 3. Değişmeyen çalışma kuralları

- **Yasaklar:**
  - `$UN`, `castfn`, `praxi`, yeni `assume`, yeni `airlock_*` yoktur.
  - Yeni C mantığı yoktur. `.cats` dosyalarına yalnız `_Static_assert` eklendi, o da kullanıcı onayıyla.
  - Yalnız tip denetleyicisi için çalışma anı denetimi eklenmez.
  - Veri türleri üzerinde her şeyi yakalayan `_` kolu ve davranış seçen bool parametre yoktur.
- **Serbest olanlar:**
  - Prelude kanıt fonksiyonları (`divmod_*`, `mul_*`, `EXP2*`).
  - Gövdeli yerel `prfn`/`primplement`.
  - İşaretsiz bit işlemleri (`g0uint_lsl_uint` vb.).
- **Davranış korunur:**
  - Lint muafiyet listeleri büyümez; sayaçlar yalnız iner.
  - Test beklentileri değişmez.
  - Davranış bit bit aynı kalır: golden'lar ve derlemede üretilen `build/*.bin` tabloları değişmez.
  - Var olan günlük metni değişmez.
  - Bu kuralların istisnası kullanıcı kararıyla verilir ve §9'a yazılır.
- **Derleme ve testler** `nix-shell` içinde, korumalı alan kapalıyken yapılır:
  - Yapılandırma: `cmake -S . -B build -DCMAKE_BUILD_TYPE=Release`.
  - Derleme: `cmake --build build --target check-build --parallel 12`.
  - `.sats`/`.hats`/`.cats` değişince temiz derleme yapılır (`rm -rf build`); artımlı derleme bunları izlemez.
- **Ekran ve kullanıcı verisi:**
  - Ekran gerektiren her test yalnız Xephyr `DISPLAY=:5.0` üzerinde koşar. `:0` asla kullanılmaz; `DISPLAY` miras alınmaz.
  - `~/.config`'e yazılmaz (`ANTHRACITE_CONFIG_DIR` kullanılır). Kişisel vault salt okunurdur.
  - Commit edilen testler yalnız sentetik ya da `vendor/` altındaki fikstürleri kullanır.
- **Biçimlendirme:**
  - Commit'ten önce atsfmt, width=100 ile çalıştırılır; komut `docs/skill.md`'dedir.
  - Tek dosyayla `--check` koşulmaz: bir kez 11 saat takıldı. Her çağrıya `timeout 900` eklenir.
- **Commit ve push:**
  - Commit mesajı Türkçe yazılır; atıf ve ortak yazar satırı yoktur; `--no-verify` kullanılmaz.
  - Push yalnız kullanıcı isteyince yapılır.
  - Commit'e girmeyenler: kök dot-dosyaları, `.agents/skills/`, `build-tsan/`, `fonts/`, `.mcp.json`, `.claude/`, `src/data_font/legacy`, `todo.md`, `docs/kalan_isler.md`.
- **`todo.md`:** Kullanıcının dosyasıdır. Kendiliğinden yazılmaz, yalnız biten satırlar silinir. Kullanıcı
  oraya not bırakır; her turda bakılır.
- **Kod biçimi:** Fonksiyonlar mantıklı alt parçalara bölünür, her fonksiyon tek iş yapar. Satır sınırı yoktur.
- **Önce CPU:**
  - Sıcak yola ölçülmeden ayırma, kopya ya da dal eklenmez.
  - Perf yalnız sakin makinede ölçülür.
  - Bütün iş en çok 12 çekirdek kullanır, 24'ün yarısı (kullanıcı, 2026-12-07). Her derleme, test ve
    lint `taskset -c` ile bir çekirdek aralığına bağlanır; ana oturum ve her ajan ayrık aralık kullanır.

## 4. Araçlar

### 4.1 Kanıt yüzleri

| Dosya | İçerik |
|---|---|
| `src/foundation/arith.sats`, `arith.dats` | `I32`, `Sz` (≤ 2^30−1), `SzLte(m)`; `ADD_FITS/SUB_FITS/MUL_FITS/DIV_FITS`; `arith_mul_bounded{A,B}` ve iki çarpım lemması. |
| `src/foundation/arith_strict.hats` | Dosya başına etkinleştirilir: onu içe alan dosyada `+ - * / %` ve tekli `~` kanıtlı işlemlere bağlanır. Düz `int` üzerinde işlem derleme hatasıdır. |
| `src/airlock.sats` | Sınamasız bağlamalar: `arith_add/sub/mul/neg`, `arith_ndiv/nmod` (doğal bölünen, pozitif bölen), `arith_div/mod` (`DIV_FITS`); 64 bitlik `llint_*` (belge koordinatı). |
| `src/foundation/pixel.sats`, `doc_pixel.sats` | Ekran pikseli `Px`/`PxSum`; belge koordinatı `DocPx` (64 bit, `DOC_PX_MAX` 2^60). |
| `src/foundation/budget.sats` | Düşmanca girdi için iş bütçesinin tek yeri: `Budget(n)`, `budget_check` → `BudgetLeft \| BudgetExhausted`, `budget_spend{n:pos}`. |
| `src/mem.sats`, `mem_array.hats` | `buf_len`/`buf_cap` → `Sz`. `bufn_copy`, `bufn_move`, `buf_append_range` (aralık tipte). `bufn_get32` → `I32`. `mem_array_make_elt/range/list_vt/grow/free`: tipli dizi, `mem_live`'da sayılır. Kapasite aşımının tek yeri: `capacity_refused`. |

### 4.2 Kalıplar

- **Çarpım:** Sabit çarpan doğrusaldır, lemma gerekmez. Değişken × değişken için `arith_mul_bounded` kullanılır.
- **Sınır ifadesi:** Üst sınırı bilinmeyen limitte `o + k`, `l - ((l - o) - k)` biçiminde yazılır.
- **Bulundu ve nöbetçi:** `NodeIxRead`, `GlyphLink(n)`, `ScalarRead` kalıpları kullanılır; kutu ayıran `Option_vt` yoktur. Tipli nöbetçi `[r | r == ~1 || ...]` kabul edilir.
- **Depolama:** `GraphMapOf` kalıbı. Eleman tipi aralıklı bir `arrayptr` olur; yazarken kanıtlanan aralık okurken tipten gelir. Sıcak yolda indisli düz kayıtlar kullanılır; datatype'lar kutudur.
- **Kapı:** Dış biçimin başlığı tek adlı kapıda bir kez tipli olgulara ayrıştırılır (`PngHdr`, `JpgHeader(mx, my, pb)`, BMP kapı zinciri). İçeride yeniden denetim yoktur.
- **Tipli ikiz:**
  - Parametre sıkılaştırması çağıranı kırıyorsa eski yüz kalır, yanına tipli ikiz eklenir (`*_of`, `*_read`, `*_at`, `*_sized`).
  - Çağıran dizini tiplenince eski yüz silinir.
  - Dönüş tipleri serbestçe sıkılaşır.
- **Boyutu tipte taşıyan sonuç:** `Decoded` datavtype (`DecodedPixels(w, h, Buf)` | `DecodedRejected`).
- **Tipli bit penceresi:** İşaretsiz kaydırmadan indisli `int` çıkmaz, yeni airlock da yasaktır.
  - PNG: bölme ve kalanla LSB-önce pencere.
  - JPEG: 24 bitlik, sola dayalı `JpgWin = (EXP2(24-k,g), MUL(h,g,l) | @{k,g,l})`, `l + g <= 2^24`.
    - n bit okumak, 2^n ile çarpıp sabit 256'ya ya da 65536'ya bölmektir; değişkenle bölme yoktur.
    - stb'nin 32 bitlik tamponuyla aynı bayt akışı için bir "bekleyen bayt" tutulur.
- **IDCT tipte:**
  - `idct_1d{b}` her çıkışı ±30610·b + bias ile sınırlar.
  - Aritmetik kaydırma, `(w + 1024·K)/1024 - K` biçiminde taban bölmesidir.
- **Kayan nokta:** Raster ve geometride kalır. Tam sayıya geçiş tek, adlı bir fonksiyondan yapılır (`n_d2i`/`iround`).
- **Ortak taban, veriyle özelleştirme:**
  - Çok biçimli tek iş için tek şablon ve adım kancası kullanılır (`tab_get$work`, `font_position_*$step`).
  - Durum seçimi için yüksüz datatype kullanılır (`WidgetLook`, `FaceStyle`).
  - Türe göre alanlı kayıt kullanılır (`Cache`).

### 4.3 Bilinen tuzaklar

- **Strict olmayan `.sats` içindeki `macdef`:** Tanımlandığı dosyanın sınamalı operatörleriyle açılır. Strict dosyada kendi makronu tanımla.
- **ATS014 ve `fn`:** ATS014 regex'i `fn`'i bildirim sınırı saymaz. Özyinelemeli `fun`'dan sonra onu çağıran bir `fn` yanlış alarm verir; onu `fun` yap.
- **ATS002 ve uzun `prfn` başlığı:**
  - ATS002 yalnız `=` işareti başlık satırında olan `prfn`'i kabul eder.
  - atsfmt 100 sütunu aşan başlığı kırar.
  - Çözüm: başlığı kısa tut (örneğin `propdef` ile) ya da lemmayı fonksiyona göm.
- **İzlenmeyen yeni dosyalar:** Lint'ler dosyaları `git ls-files` ile listeler; izlenmeyen yeni dosya
  `ats_ast_check`'i düşürür. ctest'ten önce yeni `.hats`/`.dats` için `git add` yap. Commit'ten önce
  denetlemek için geçici `GIT_INDEX_FILE` ve `git add -N` kullan.
- **Harici diff aracı:** `git diff` bu makinede harici bir diff aracına bağlı. Yama üretirken `git diff --no-ext-diff` kullan.
- **Worktree hazırlığı:** Worktree'de `.agents/skills` (izlenmiyor) ve boş `src/data_font/legacy` yoktur.
  Ana checkout'tan kopyalanmalı ya da oluşturulmalıdır. Yazı tipleri artık `vendor/` altında izlendiği
  için `fonts/` gerekmez.
- **nix-shell dışında commit:** pre-commit hook atsfmt denetimini atlar, çünkü patsopt PATH'te yoktur. Commit'i `nix-shell --run "git commit …"` içinden at.
- **Eski kaynağı ayrı derlemek:**
  - ATS sembol adları mutlak `.sats` yolunu içerir.
  - Eski kaynağı ayrı derlerken göreli `#include`'lar depo kopyasına çözülür.
  - Çözüm: yolları mutlak yola çevir, eski `.sats` dosyalarını kaldır.
- **Dosya başına sayaç:** `ats_purity`'yi `ats_modules.module_of` ve `in_effect_region` yamalı koştur:
  `module_of = lambda p: p if p.startswith('src/<dizin>') else o(p)`.
- **Paralel dallarda toml çakışması:** `--ours` al, sonra satırları `ats_purity.py --all` iletilerindeki ölçülen değere indir.
- **Taşınan kod ve `ats_paranoid`:** pre-commit'teki `ats_paranoid` değişen satırları raporlar. Taşınan kod
  "yeni" alarm gibi görünür; dosya toplamı değişmediyse gerileme değildir.

## 5. Sayaç kuralları

Sayaçlar dizin başına dondurulmuştur ve yalnız iner. Bir sayaç düşünce lint "tabloyu indir" der; 0'a
inen satır silinir ("0'da durdur": satırı silinmiş dizinde kalıp geri gelemez, 0 yazılı satır lint
hatasıdır). `tcb.toml` donuktur: yalnız silme ve yeniden ifade. Gerçek
değer şu komutlarla alınır:
- `python3 tools/lint/ats_purity.py --freeze TABLO`
- `python3 tools/lint/c_arith.py --build-dir build --freeze`

| Kural | Tablo | Sayılan |
|---|---|---|
| ATS024, M007 | `pure_effect_calls` | Saf modülde `println!`, `log_*`, `performance_*`, `gl*` çağrıları ve bunların yüzlerinin içe alımı |
| ATS025 | `airlock_int_calls` | `airlock_int/int0/pos/i32` |
| ATS026 | `checked_narrowing` | `checked_*`, kutu ayıran `nat_ix` |
| ATS027 | `untyped_local_sentinels` | Tipsiz `~1` (yerel dönüş, değişken, parametre) |
| ATS028 | `found_records` | İndeksiz `found: bool` kaydı; tipsiz kaydın `found = false` / `@(false, 0)` değeri |
| ATS029 | `flag_params` | Davranış seçen `bool` parametre |
| ATS030 | `fuel_functions` | Yakıt parametreli fonksiyon |
| ATS031 | `capacity_branches` | `bufn_capacity` çalışma zamanı dalı |
| ATS032 | `plain_arith_calls` | `iadd/isub/imul/idiv/imod` |
| ATS033 | `int_kind_uses` | Düz `int`'in takma adları (`StoredWord`, `ByteOffset`…) |
| ATS034 | `range_copies` | Sessiz kırpan C aralık kopyaları |
| ATS035 | — | Tablo ya da muafiyet büyümesi commit'i durdurur |
| ATS036 | `ignored_signals` | Atılan sonuç; hata kurucusunun sabite çevrilmesi |
| ATS038 | `unannotated_effects` | Saf çekirdekte etki açıklaması olmayan `fun`/`fn` bildirimi (`:<>`, adlı etki ya da `:<1>`) |
| ATS039 | `plain_int_decls` | Bildirilen tipte düz `int` ya da `I32`: parametre, dönüş, kayıt alanı, kurucu argümanı (C bağı sayılmaz; yerler: `--list-plain-int YOL`) |
| ATS037 | — | `src/mem_array.hats` ve `src/mem.dats` dışında prelude `arrayptr_*` depolama çağrısı (make/free/encode/copy…) |
| C-ARITH | `checked_calls` | Üretilmiş C'de kanıtsız (prelude'un düz `int`/`lint`/`llint`) aritmetik çağrısı |

`iadd/isub/imul/idiv/imod/imin/imax` A9'da silindi (2026-12-19); `src` kökündeki C-ARITH 3630'dan 605'e, sonra
0'a indi: kalan 605 çağrının hepsi `common.hats`'teki `iabs` gövdesiydi (onu içeren her birimde bir kez), `iabs`
yalnız testlerde kullanılıyordu ve kaldırıldı. `src/ingress`'te kalan 2 çağrı `tick_of`'un tiplenmemiş `lint`
saat okumasını (`mono_ns`) bölmesi; tiplemek yeni bir C sınırı güveni ister. C-ARITH her yerde 0 olunca
`checked_int.cats` silindi (2026-12-19); C-ARITH artık prelude'un düz `int`/`lint`/`llint` işlem adlarını
(`atspre_g0int_add_int` vb., g0 ve g1) lint içindeki sabit listeyle sayar, kanıtlı yolun `_int32`/`_int64`
adlarını saymaz; tablo boş kalır.

## 6. Test hedefleri

- **Derleme ve testler:**
  - `check-build`.
  - `ctest -LE perf` (336 test).
  - `ctest -L golden` (3 test).
  - `ctest -L jpeg` (156 test).
  - Çekirdeğe ya da işçi yoluna dokunulduysa `-L tsan`, `build-tsan` dizininde.
- **Perf:** `check-perf` hedefi bütçeleri ve ölçeklemeyi sınar; sakin makinede koşulur.
- **Atlanan testler:** `check` hedefi atlanan testi hata sayar (`tools/test/ctest_strict.py`).
- **Bütçeler:** `performance_budgets` testi ilk kare, boşta ve kaydırma sayaçlarını §2'deki sınırlarla karşılaştırır.

## 7. Yöntem

Her aşamada aynı yedi adım uygulanır, mümkünse her biri ayrı commit olarak:

- **S1 etki → veri:** Modül başına yüksüz bir `datatype XReason` ya da çıkış kaydı. Günlük METNİ değişmez,
  yalnız basan yer değişir.
- **S2:** Nöbetçi ve bulundu kayıtları tiplenir.
- **S3:** Kayıt alanları ve depolama tiplenir.
- **S4:**
  - İç değişmez dalları ve günlükleri kanıtla silinir; `airlock_int` kalkar.
  - Dış veriyi bir kez ayrıştıran kapı kalır ve adı konur.
- **S5:** `#include "foundation/arith_strict.hats"`.
- **S6:** Yakıt, gerçek bir ölçüye ya da `budget.sats`'a çevrilir.
- **S7:** Bayrak parametreleri `Toggle`'a, adlı bir türe ya da iki ayrı fonksiyona çevrilir.
- **Ek olarak:** Saf fonksiyonlara `:<>` eklenir.

Düzen:

- **Roller:**
  - Ana oturum diff'i ve ham çıktıyı satır satır denetler. Küçük düzeltmeyi kendisi yapar, büyüğü ajana
    geri verir. Ardından master'a alır, doğrular ve commit eder.
  - İşi ajanlar yapar. Öncelik Sonnet'tedir; kanıt ağırlıklı, tasarım ağırlıklı ya da geniş arayüz
    değiştiren işte Opus kullanılır.
  - Ajan raporu kanıt sayılmaz.
- **Paralellik:**
  - Bağımsız modüller aynı anda yürütülür; her ajan kendi git worktree'sinde ve kendi `build/` dizininde
    çalışır.
  - Ortak yapraklar donuk ilan edilir. Ajan orada değişiklik isterse yapmaz, tam imzasıyla raporlar.
    Bunlar aşamanın kapanış diliminde tek ajanla yapılır.
  - Sıralı istenen seriler (örneğin ortaklaştırma) tek ajanla, aynı anda tek iş olarak yürür.
- **Ajan brifi:** §7.1'deki şablona atanan dizin, güncel sayaçlar ve BASE commit eklenir. İş adımları "0.
  adım: iş zaten yapılmış mı, bak" ile başlar.
- **Kesintiye karşı:** Ajan her yeşil adımı kendi dalına commit eder (atsfmt ile ve nix-shell içinden).
- **Master'a alma:**
  - Dal master ucundan başladıysa `git merge --ff-only` kullanılır.
  - Paralel dallar sırayla `cherry-pick` edilir. Sayaç tabloları çakışınca "ours" alınır ve birleşik
    ağaçtan yeniden dondurulur; hiçbir satır artmamalıdır.
  - C-ARITH tablosu birleşik ağacın temiz derlemesinden sonra indirilir.
- **Doğrulama:** Ana oturum her alımdan sonra şunları koşar:
  - temiz derleme;
  - `ats_purity --all`, `ats_modules`, `c_arith`;
  - `ctest -LE perf`, `ctest -L golden`;
  - bütçe sayaçları.

  Aşama sonunda ayrıca `check-perf` koşulur.
- **Perf:**
  - Ajanlar paralel çalışırken süre ölçülmez.
  - Aşama sonunda sakin makinede tek bir A/B yapılır: `taskset` ile sabit çekirdek, dönüşümlü koşu, ortanca.
  - Tek ikili A/B'si ±%3–5 yerleşim gürültüsü taşır. %5'in altındaki farkta önce bir A/A tabanı koşulur.
    Sonra taban ikiliye 64/128/192/256 bayt dolgu eklenmiş varyantlar kontrol olarak koşulur
    (`docs/performans_analizi.md`, son iki bölüm).
  - Değişmeyen bir modül aynı düzenekte kontrol olarak tutulur. Örnek: A4'te PNG, aynı kaynak, +%1,4…3,5 düzenek sapması.
  - İlk kare fikstürlerine dokunmayan aşamada `tools/performance/ab_compare.py` yerine, o modülün eski ve
    yeni nesnelerini aynı sürücüye bağlayan bir düzenek kullanılır.
  - Açıklanamayan yavaşlamada durulur ve kullanıcıya sorulur.
- **Farklı koşu:** Çözücü ve ayrıştırıcı değişikliklerinde eski ve yeni sürüm 20–40 bin girdiyle karşılaştırılır.
- **Lint tablosunun büyümesi (ATS035 yeniden dondurma):** Bir sayaç tablosu yalnız şu dört koşul birlikte
  sağlanırsa büyüyebilir:
  1. Tablo `ats_purity.py`'nin kendi tablosudur.
  2. Aynı commit'te `ats_purity.py` değişmiştir.
  3. Commit hiçbir ATS kaynağına dokunmaz.
  4. Tablo gerçek sayıya satır satır eşittir.

  Lint düzeltmesi her zaman tek başına ve önce commit edilir.
- **Durma noktaları:**
  - §2'de bir değişiklik;
  - yeni bir `tcb.toml` varsayımı;
  - `.cats` değişikliği;
  - muafiyet ya da bütçe değişikliği;
  - açıklanamayan yavaşlama;
  - planın "kullanıcı kararı" maddeleri.

  Her aşama sonunda commit edilir ve sonraki aşama için sorulur.

### 7.1 Ajan brifi şablonu

Her brife yalnız işe özgü bölüm eklenir: BASE commit, atanan dizin ve dosyalar, hedef sayaçlar, donuk ortak
yüzler, CPU aralığı.

- **Önce oku:**
  - `docs/skill.md` (ev kuralları, atsfmt) ve bu belge (§2–§4, §7).
  - Kanıt yüzleri: `src/foundation/arith.sats`, `arith_strict.hats`, `pixel.sats`, `doc_pixel.sats`,
    `src/airlock.sats`, `src/mem.sats`, `src/mem_array.hats`, `src/foundation/budget.sats`.
  - Kabul görmüş dilimlerin biçimi için örnek commit'ler.
- **Kurulum:**
  - `git reset --hard <BASE>`; ardından `git log -1` ile doğrula.
  - `.agents/skills`'i kopyala ve `mkdir -p src/data_font/legacy` çalıştır.
  - Kendi `build/` dizinini kullan. Her şey nix-shell içinde koşar.
  - Her derleme ve test `taskset -c <aralık>` altında, `--parallel` = çekirdek sayısı ile koşar.
- **Kurallar:** Bu belgenin §2 ve §3'ü geçerlidir.
  - Hiçbir tablo satırı büyümez. Büyümesi gerekecekse dur, satırı ve nedeni raporla.
  - Aklama yoktur: yalnız sınır için kırpma ya da yalnız çözücü için çalışma anı denetimi yazılmaz.
  - Yeni `event=... status=...` satırı eklenebilir; var olan günlük metni değişmez.
  - Test beklentisi yalnız istenen davranışın kendisi değiştirirse değişir. Her değişiklik
    `dosya:satır, eski → yeni, neden` biçiminde raporlanır.
  - Golden değişirse ayrı, son bir commit'e konur. Önce/sonra görüntüleri raporla birlikte verilir.
  - Ayarlar `Opt`/`RunPrefs` mekanizmasını kullanır; etiketler Türkçedir.
- **Doğrulama (temiz derleme):**
  - `ats_purity --all`, `ats_modules`, `c_arith`;
  - `ctest -LE perf`, `ctest -L golden`;
  - bütçe satırları;
  - atsfmt (`timeout 900`).

  Derlemeyi `head`'e borulama; günlükleri dosyaya yaz.
- **Commit:**
  - Kendi dalında, nix-shell içinden, `ANTHRACITE_ATSFMT` ortam değişkeniyle commit at.
  - Mesaj Türkçe olur; atıf ve `--no-verify` yoktur.
  - §3'teki "commit'e girmeyenler" listesine uyulur.
- **Rapor (bir kez, arka plan işleri bitince):**
  - commit'ler;
  - kullanıcının göreceği değişiklik;
  - değişen test beklentileri;
  - lint satırları (önce → sonra);
  - ham test ve bütçe satırları;
  - yapılmayanlar ve nedenleri.

## 8. Kanıtlanamayanlar (`tools/lint/tcb.toml`)

| Varsayım | Not |
|---|---|
| `compiler_and_prelude` | |
| `c_int_is_32_bits` | Derlemede doğrulanıyor. |
| `c_long_long_is_64_bits` | Derlemede doğrulanıyor. |
| `little_endian_host` | Derlemede doğrulanıyor. |
| `c_compiler` | |
| `boundary_c` | |
| `platform_libraries` | |
| `liveness` | |
| `memory_exhaustion` | |
| `c_cells_hold_their_writes` | Çekirdeğin C hücreleri (kök, iş parçacığı yerel, tablo sözcüğü) yalnız tek tipli bağlamayla yazılır; okuma aynı tipi döndürür (kullanıcı onayı, 2026-12-19). Arena belleği (segment başlığı, blok bağı) bu değildir, okunduğu yerde denetlenir. |

Yeni varsayım bu listeye yalnız adıyla ve kullanıcı onayıyla girer.

## 9. Bilinçli davranış, günlük metni ve bütçe değişiklikleri

- **Günlük metinleri (A3):** `image_shorter_than_lookup/graph/cache`, `layout_outside_image`, `set_outside_image/span`.
- **Glif koşusu (A3):**
  - `glyph_run_ligate` count ≥ 2^29 abort yerine `GlyphNode` döner.
  - Ligatür bileşen sayısı ≥ 2^29 `Reference` döner.
  - İşaret matrisi ve ligatür sorgusu kısa tamponla günlüklü eşleşme-yok döner.
  - cmap12'de `first` < 0 ya da > 65535 ise glif 0 döner.
- **BMP (A4):** Saçma genişlik (INT_MIN+1 gibi) süreci durdurmaz, reddedilir.
- **JPEG (A4):**
  - Katsayı tamponu SZ_MAX'ı aşan ilerlemeli resim süreci durdurmaz, reddedilir.
  - 256'dan çok kodlu DHT, boyutlar okunurken reddedilir.
- **`img_resize` (A4):** Hedef kenar 1..8192 dışındaysa 0 döner. Çağıranların hiçbiri bu aralıkta değil.
- **`ast_reparse_v2` (A5 karar 13):**
  - Şu koşullardan biri tutmazsa günlüksüz olarak tam `ast_parse_all`'a düşer: `at` metin içinde,
    `newlen` kalan metne sığıyor, `oldlen` 0..SZ_MAX içinde. Bugün hiçbir çağıran böyle bir girdi üretmiyor.
  - Günlük yok, çünkü etki tablosunu büyütür.
- **A5 kararları:**
  - `indent_cols` 4 sütunda doyar; çağıranlar yalnız `<= 3` soruyor.
  - `doc_push_node` ve `mark_hidden_lines` silindi.
- **A6 `search` (hepsi saçma ya da bozuk girdi):**
  - Katlanmış sorgu 16384 baytı aşarsa desen yok; istek zaten 4096 baytta reddediliyor.
  - `search_append_matches` negatif satır sayacını bir kez günlükler ve kesik döner. Önceden satır başına günlüklüyordu.
  - Toplanan aralık metnin dışındaysa yazım durur. Önceden çöp satır yazılıyordu.
  - `search_next_result` INT_MIN/MAX yakınında taşmak yerine sarar.
  - Bozuk done kaydı (`first + count > INT_MAX`) dosyayı kesik sayar.
  - Bloom eski yüzüne 0..255 dışı bayt gelirse yazılmaz ya da "içerebilir" döner.
  - `ix_doc_find` uçtaki `from_pos` ile abort etmez.
  - Bozuk yol ya da terim sözcüklerinde taşma abort yerine dizinlenmez, bulunmaz ya da "içerebilir" döner.
  - Günlüğü silinen yerler yalnız tipte ölü dallardır: `negative_symbol_count`, `negative_path_hash`,
    `negative_scalar`, `negative_length`, `ranges_do_not_fit`, `negative_row_count`, `row_rejected("meta"|"jump")`.
- **A6 sonrası kararlar (2026-12-09):**
  - Katlanmış sorgu kapısı günlüksüz kalır.
  - D3 kerning testi kayıtsız kalır.
  - `ot_reverse_slot_cost` kanıtlı `int` oldu. Satır birimi sabit 24 bayttır (`OT_COVERAGE_ROW_BYTES`,
    bütçe birimi); `sizeof<OtCoverageInfo> = 24`, `gsub_reverse_conformance` testinde denetlenir.
  - `ScriptExtensions` kapıda tipli dizilere okunur. Bozuk tabloda iki dizi ayrılıp bırakılır; ret aynı
    kalır, ikili dosya değişmez.
  - Özyineleme gövde kesme düzeltmesi (ATS010/ATS014) lint'e girdi; muafiyet eklenmedi.
  - Yerleşim gürültüsü (sıralama dosyası, PGO/BOLT) A9'a ertelendi.
- **D6:**
  - Saat çekirdekten çıkınca perf evreleri aynı noktada ölçülür: zaman kabukta alınır, çekirdeğe veri olarak geçer.
  - Anlamı değişmek zorunda kalan evre olursa A7'de sorulur.
  - `text_file_free` ATS036 A8'de yıkıcı sonucu tüketecek biçimde çözülür; istisna eklenmez.
- **Satır genişliği (2026-12-10, bütçe istisnası, `b92219e5`):**
  - Varsayılan metin sütunu 80'den 100 karaktere çıktı; yeni "Satır genişliği" ayarının aralığı 40..120.
  - Bu yüzden `warm_scroll_wheel` p95 sınırları yükseldi: `alloc_calls` 250 → 290, `heap_allocs` 680 → 750.
  - 80 sütunda sayaçlar değişmez (229/615); 100 sütunda 262/678.
- **Ortaklaştırma serisi (2026-12-11):**
  - Önizlemede çift tık zaman sınırı editörle aynı oldu (`<=`).
  - `font_text_paint` raster hatasını günlükler.
  - Seçim ve bağlantı isabeti, çok derin ya da boş gömülü belgede damga isteği göndermez.
- **Kalın yazı (2026-12-11, `a6ce42be`):** 1 px sağa kaydırılmış ikinci basım kaldırıldı; tek geçişte
  çiziliyor. `strong_double_strike` testi `strong_one_pass` oldu.
- **IBM Plex Mono (2026-12-11, `2f34fbf4`..`7fce9b0a`):**
  - Yazı tipi seçimi kaldırıldı. Eski config'teki `font_path` sessizce yok sayılır.
  - Prefs dosyası yoksa açılışta `config.json` yazılır.
  - `font_pick_contracts` silindi.
  - Bütçe istisnası (kullanıcı onaylı): ilk karede `gl_flush_calls` 85 → 120 (ölçülen 119); `warm_scroll_wheel`
    p95 `heap_allocs` 750 → 800 (temiz koşuda 678). Neden: üç biçem yüzünün glifleri atlasa yükleniyor ve
    her yükleme `rend_tex_sub_r8` içinde boşaltma yapıyor. Bu boşaltma sonradan kalktı: sınırlar bugün 6 ve 320.
- **A7 küçük dizinler (2026-12-16):**
  - Arama panelinde kaydırma tek kapıdan geçer; sınırı aşan kaydırma `scroll_above_limit` nedeniyle reddedilir.
  - Tipte imkânsız olduğu için silinen günlükler: `tab_history_trim` (imleç düşen kayıtta) ve negatif ağaç
    satır sayısının üç günlüğü (`tree_row_store negative_row`, `reveal_in_tree`, `tree_visible_count`).
  - Ağaç satırının derinliği okunurken 0..6 (`TreeDepth`) aralığında denetlenir; dışındaki satır tabloda
    yok sayılır (tarama en çok 6 düzey yazar).
  - Bileşenler genişliği, yüksekliği, iç boşluğu ve simge boyunu tipli alır (`UiLen`, `UiPad`, `PxNat`);
    negatif iç boşluğun iki günlüğü (`ui_draw_fitted`) ve negatif uzunluğunki (`fit_str_bytes`) kalktı.
    Metni olmayan ya da yeri kalmayan kutu bir şey çizmez. Yer de tipli: `UiX`, `UiY`, `UiIn`.
  - Görsel satır tablosu (`visual_rows`): satır sayısı, konumlar, yükseklik ve taban çizgisi tipli. Kayıt
    okunurken bir kez denetlenir; hiçbir yazıcının üretmediği bozuk kayıt `broken_record` ile günlüklenir ve
    satır yok sayılır. Birleştirmede tabloya sığmayan satır kopyalanmaz, `rows_full` günlüğü yazılır
    (önceden `int` taşardı). İşçi sonucu, adlandırdığı satır, konum ve satır aralığı geçerliyse kaydedilir.
- **Matematik kutusunun üst sınırı (2026-12-16, kullanıcı onaylı):** Bir formülün ve içindeki her kutunun
  genişliği, üstü ve altı en çok `PX_MAX` (2^24 piksel). Aşan kutu bu sınırda kesilir (`mbox_make`); önceden
  toplam sürüyordu ve `int` taşabilirdi. Sınırın altında ölçü ve çizim aynı. Bu sınırla `math_layout.hats`in
  bütün iç hesapları kanıtlı; yalnız formülün yatay yerine eklenen iki toplam düz `int`.
  Tipte imkânsız olan `math_stroke negative_rows` günlüğü kalktı.
- **Görsel boyutunun üst sınırı (2026-12-16, kullanıcı onaylı):** En boy oranıyla hesaplanan kenar en çok
  `PX_MAX` (2^24 piksel); aşan kenar bu sınırda kesilir (`image_scaled`). Önceden çarpım `int` taşabilirdi.
  Sınırın altında ölçü ve çizim aynı. Yüklenen görselin kenarı önbellekte `ImagePx` (−1..8192), yazı
  sütununun genişliği yerleşim boyunca `PxNat`.
- **Herhangi bir `int`'in 64 bite genişletilmesi (2026-12-16, kullanıcı onaylı):** `airlock.sats`
  `llint_of_any_int`, sonucun 32 bit aralığında olduğunu söyler; dayanağı var olan `c_int_is_32_bits`
  varsayımıdır (`tcb.toml`), yeni C yoktur. Fare, pencere ve bölme koordinatları belge hesabına böyle girer.
- **Çizimde kaydırma 64 bit (2026-12-16, kullanıcı onaylı):** Satırın, düğümün ve tıklamanın belge içi yeri
  `DocPx` üzerinde hesaplanır. Pencereye `docpx_offset` ile geçilir: görünüme uzaklığı 2^30 pikseli aşan bir yer
  o uzaklıkta kesilir. Yakın yerlerde sonuç aynıdır.
- **Belge boyu, saklanan kaydırma ve kaydırma çubuğu 64 bit (2026-12-16, kullanıcı onaylı):** Yerleşim bandı,
  sekmenin ve geçmişin kaydırması, önizleme kutusu ve çubuk `DocPx`/`DocY` tutar. Görünen farklar yalnız uçlarda:
  - 2^31 pikseli aşan belgenin boyu ekranda artık 0 sayılmaz. `int` döndüren `doc_layout_mode` reddetmeyi
    (`reason=beyond_int`) sürdürür; onu yalnız testler ve belge iç denetimi kullanır.
  - Çubukta `ray * görünen` ve `kaydırma * yol` çarpımları 32 bitte taşıyordu (800 piksellik rayda yaklaşık
    2,7 milyon pikselden sonra başparmak yanlış yerdeydi). `docpx_scaled` taşmadan aynı bölümü verir. 2^31 pikseli
    aşan belgede iki uzunluk birlikte yarılanır; hata rayın bir pikselinden küçüktür.
  - Oturum dosyası biçimini korur: 2^31 - 1'i aşan kaydırma o sayıyla yazılır.
  - Satırın, düğümün ve gömülü belgenin pencereye verilen boyu `docpx_height` ile 2^30 pikselde kesilir.
- **Sekme sayısının üst sınırı (2026-12-17, kullanıcı onaylı):** En çok `TABS_MAX` = 65 536 sekme açık
  olur; sınır `TabList`'in `TCons` yapıcısında tiplidir. Sınırdayken yeni sekme, kopya ya da dolu listeye
  yapılan açılış açılmaz, `event=tab_open status=rejected reason=tab_limit limit=65536` yazılır ve belge
  bırakılır. Taşıma ve yerinde değiştirme sayıyı korur. Bu sınırla sekme sayacı ve sekme şeridinin sıra
  yürüyüşleri kanıtlı. Aynı metni yazan iki `buf_length` günlüğü tek yardımcıdan geçer (metin aynı).
- **Sekme geçmişi, tuş tablosu ve yanıt belleğinin üst sınırı (2026-12-17, kullanıcı onaylı):** Üç
  liste de en çok 65 536 kayıt tutar; sınır yapıcının tipindedir, sayaçları kanıtlıdır ve
  `ui_tab_count.dats`, `ui_keymap_count.dats` kalktı, `render_effects.dats` strict.
  - Sekme geçmişi sekme başına birdir (`TABS_MAX`): dolu listeye ekleme ve kopya yapılmaz; sekmenin
    kendisi zaten açılmadığından ret `tab_open` günlüğünde görünür.
  - Tuş tablosu (`KEYMAP_MAX`): `keymap_bind` dolu tabloya yeni diziyi eklemez ve `false` döner (var
    olan dizi yine bağlanır); `keybindings.json` okuyucusu bunu `config.keybinding` reddi olarak
    (`keymap_full`) yazar.
  - Yanıt belleği (`MEMO_MAX`): dolu bellek yeni istek açmaz (arama yok okunur); kabuk her karede
    `event=memo_ask status=rejected reason=memo_limit limit=65536` yazar.
- **Gömü görünüm listesinin üst sınırı (2026-12-17, kullanıcı onaylı):** Liste (`ViewList`) en çok
  65 536 görünüm tutar (`VIEWS_MAX`); sınır yapıcının ve `Cache.views` alanının tipindedir, bekleyen ve
  hazır sayaçları kanıtlıdır.
  - Dolu listeye bekleyen görünüm işaretlenmez (gömü yine yüklenir ve çizilir); hazır görünüm saklanmaz,
    geometrisi belgesine geri konur.
  - Kabuk her karede `event=embed_view status=rejected reason=view_limit limit=65536` yazar.
  - Bayt toplamları hâlâ denetimli: `doc_geometry_bytes` görünüm planlarının tipsiz bayt alanlarına
    (`VisualPlans`, `sizeof` çarpımları) dayanıyor.
- **Zaman değerlerinin üst sınırı (2026-12-17, kullanıcı onaylı):** `Instant` en çok 2^62 ns (~146 yıl
  açık kalma), `Duration` en çok 2^60 ns, `Deadline` ~1 ile `INSTANT_MAX + SPAN_MAX` arası; üçü de
  `llint` (`foundation/instant.sats`). Toplamlar `doc_pixel_ops`'un kanıtlı 64 bit işlemleriyle
  yapılır; yeni güven eklenmedi (`c_long_long_is_64_bits`).
  - Saat okuması `Tick`'ten kurulur; `tick_of` 2^31 - 1 saniyeyi (~68 yıl) aşan okumayı negatif okuma
    gibi reddeder (`clock_zero`).
  - `mem.dats`'taki `anth_ms` kalktı; yerine `selftest.dats`'ta tipli `elapsed_ms` var. `frame_trace` ve
    pano bekleme süresi de tipli.
- **Dikey gezinme penceresinin satır 0'da kırpılması geri geldi (2026-12-17):** `352f0a1a`
  `visual_wrap_lines`'ın negatif ilk satırı 0'a kırpmasını reddine çevirmişti; imleç ilk 8 satırdayken
  dikey hareket komşu satırları sarmıyor, `visual_wrap_lines ... negative_first` basıyordu. Pencere
  artık çağıranda (`window_first`) kırpılır, `VisualLineRange.first` doğal sayıdır ve ret günlüğü kalktı.
- **Yerleşimin bozuk ya da sınır dışı kayıtları (2026-12-16):**
  - Yeniden yerleşim sınır dışı bir kayda rastlarsa kısmi sonucu bırakır, belgeyi baştan yerleştirir.
  - Görsel dizin (düğüm altları) `int` tutar: 2^31 - 1'i geçen düğümden sonrası dizine girmez
    (`visual_index ... beyond_int`), arama o düğümlerde 64 bitlik tabloyu okur. Dizini büyütmek her belgede
    düğüm başına 4 bayt harcardı.
  - Bir satırın görsel satır sayısı baytlarının izin verdiğini aşarsa sayı reddedilir (`beyond_line_bytes`)
    ve boy metinden hesaplanır.
- **Ekrandaki dikey yer tipli (2026-12-16, kullanıcı onaylı sınır):** Fare ve pencere koordinatları zaten
  `px_gate` ile ±2^24 pikselde süzülüyordu (aşan olay günlüklenip atılır); sınır artık çizim ve tıklama
  kodunda tiple taşınır.
  - Bir belge ya da içerik yeri pencereye `docpx_window` ile geçer (`WindowY`, ±2^30). Daha uzağı o uzaklıkta
    kesilir; iç içe gömmeler de bu aralıkta kalır. Yakın yerlerde sonuç aynıdır.
    Önceden yalnız kaydırma farkı kesilir, belgenin üst kenarı sonra eklenirdi: 2^30'dan uzak bir satırın
    yeri o kenar kadar kaydı (`scroll_past_int` beklentisi, kullanıcı onaylı).
  - Ayarlar penceresinin içerik boyu 64 bitte toplanır, 2^30 pikselde kesilir. Birleştirme penceresi
    de öyle (aşağıda).
  - Not başlığının yüksekliği ve belgenin üst kenarı 2^30 pikselde kesilir (`docpx_height`).
- **Gömme girintisi 2^24 pikselde kesilir (2026-12-17, kullanıcı onaylı sınır):** Gömülü notun kutusu, satır
  başındaki boşlukların genişliği kadar sağa kayar; bu kayma en çok `PX_MAX` (`embed_box_indent`). Önceden sınır
  yoktu ve `int` taşarsa süreç duruyordu. Sınırın altında yer ve çizim aynı.
  - İç içe gömmede her düzey x'i en çok 2 * `PX_MAX` sağa taşır. Düzey (`EMBED_LEVEL_MAX` = 8) görünümün ve isabet
    kutusunun tipindedir (`ReadViewAt(l)`, `EmbedHitBoxAt(l)`), bu yüzden başka kesme gerekmez.
  - Düzey artık belgeden okunmaz, çizimle birlikte taşınır: sekme 0, önizleme 1, gömülü not bir fazlası.
- **Alıntı ve callout kutusunun girintisi 2^24 pikselde kesilir (2026-12-17, kullanıcı onaylı sınır):** Kutu,
  kendisini saran her alıntı ve callout için bir girinti kadar sağa kayar; bu kayma en çok `PX_MAX`
  (`container_indent`). Önceden derinlik çarpı girintinin `int`'e sığdığı kanıtlı değildi. Sınırın altında
  çizim aynı.
- **Birleştirme penceresinin içeriği 2^30 pikselde kesilir (2026-12-17, kullanıcı onaylı sınır):** Satır sayısı,
  parçaların yeri ve boyu, toplam ve kaydırma `WindowH`. Aşan yer o sınırda durur (`merge_place_after`,
  `merge_rows_add`); sınırdan sonraki satırlara kaydırılamaz. Önceden toplam 2^31'i aşınca süreç duruyordu.
  Sınırın altında yerleşim, çizim ve kaydırma aynı.

- **İş sayaçları kabukta, aşama süreleri çekirdekte (2026-12-17, kullanıcı kararı):** visual ve render artık
  `performance_note` çağırmaz; saydıkları işi (`wrap_builds`, `wrap_lines`, `paint_rows`, `embed_hits`,
  `embed_misses`, `media_index_builds`) o iş parçacığının `Font`'undaki `WorkTally`'ye yazar
  (`font_count`, `foundation/work_tally.sats`). Kabuk bu kaydı `font_work_publish` ile sayaçlara aktarır
  (`core_runtime/work_publish.sats`):
  - Ana iş parçacığı olay boşaltmasının ve her karenin sonunda, işçi her satır kaydırma işinin sonunda aktarır.
    Toplamlar ve her iş parçacığının payı (`main_wrap_lines`) önceki gibidir.
  - Bu sayaçları okuyan testler okumadan, `performance_reset` ve `performance_enable`'dan önce aktarır;
    beklenen değerler aynıdır.
  - Aşama süreleri (`performance_mark`/`performance_mark_end`, `visual_prepare` ve `visual_paint`) çekirdekte
    kalır: bu fonksiyonları çağıranların hepsi render'dadır ve kabuk aynı sınırları ölçemez. Saat yalnız profil
    açıkken okunur ve hiçbir karar ona bağlı değildir. `pure_effect_calls` tablosunda visual'ın 16 çağrısı bu
    yüzden kalır.

- **Render'ın çizim günlükleri kare sonunda (2026-12-17, kullanıcı kararı):** Çizim sırasında basılan dört
  günlük (`image_upload ... no_texture`, `image_size ... requested_over_px_max`,
  `view_geometry ... node_count_changed`, `VIEWER Gorsel yuklenemedi`) artık `Cache`'in `reports` listesine
  `RenderReport` olarak yazılır. Kabuk `app_draw`'ın sonunda `cache_reports_take` ile alır ve aynı metinle,
  oluştukları sırayla basar.
  - Günlükteki yerleri değişti: çizim sırasında değil, karenin sonunda görünürler. Olay işlenirken oluşan bir
    rapor bir sonraki karenin sonunda basılır.
  - Uygulamanın kendi `Cache`'i dışındaki önbellekler (öz testler, testler) raporlarını basmaz;
    `cache_free` onları siler.
- **Satır kırmanın günlükleri Font'un rapor listesinde (2026-12-18, kullanıcı kararı):** `visual_wrap`'ın
  beş günlüğü (iki `line too long for break tables`, `row table full ...`, `visual_shaped ... broken_row`,
  `visual_shaped ... reason=<neden>`) artık çalışan iş parçacığının `Font`'una `WorkReport` olarak yazılır
  (`font_report`). Kabuk sayaçları aktardığı yerde (`font_work_publish`: işçide iş bitince, ana iş
  parçacığında olay boşaltmanın ve karenin sonunda) aynı metinle, oluştukları sırayla basar.
  - Günlükteki yerleri değişti: oluştukları anda değil, o aktarma noktasında görünürler.
  - Aktarma çağırmayan testlerin raporları basılmaz; `font_free` onları siler.
- **Sekme tavanı reddi tipli yanıtla (2026-12-18, kullanıcı kararı):** Sekme koyan yedi fonksiyon
  (`tabs_add`, `tabs_append`, `tabs_replace`, `tabs_clone_tab`, `tabs_open_note` ve `TabOpenedDone`
  ile `tabs_open_checked`, `tabs_open_kept_stamped`) `TabsPut` döndürür: `TabsPutDone` ya da liste
  `TABS_MAX` sekmeyi tuttuğu için `TabsPutFull`. Kabuk `app_tabs_put` ile açar ve reddi eski metinle
  (`event=tab_open status=rejected reason=tab_limit limit=65536`) basar; günlük çağrının hemen
  ardından, eskisiyle aynı yerde çıkar. Testler yanıtı sessizce açar, reddi sekme sayısından okur.
- **Ağaç listeleme kesmesi tarama yanıtında (2026-12-18, kullanıcı kararı):** `MAX_TREE_ENTRIES`
  (1 000 000) girdiyi aşan bir dizin listesi kesilince ağaç `TreeScanCut(yol, kalan yürüyüş)` döndürür.
  Kabuğun tarama döngüsü (`tree_effects.dats`) uyarıyı eski metinle basar ve `tree_scan_continue` ile
  sürdürür; uyarı aynı tarama adımında, eskisiyle aynı sırada çıkar.
  - Döngünün bütçesi kesmeye de bir birim harcar; `TREE_SCAN_BUDGET` 4002'den 8004'e çıktı. En çok
    `MAX_TREE_ITEMS + 1` listeleme ve listeleme başına en çok bir kesme olduğundan bütçe ulaşılabilir
    hiçbir durumda tükenmez, eskisi gibi.
- **Arama sonucu kaydırması tipte (2026-12-18, kullanıcı kararı):** `search_visible_hit` kaydırmayı
  `Sz` (0..SZ_MAX) olarak alır; kabuğun `hscroll`'u zaten bu tipte. Negatif ve SZ_MAX üstü ret
  dalları, günlükleri ve `airlock_int` kalktı. `search_geometry_contracts`'taki negatif kaydırma
  girdisi artık yazılamadığı için testten çıktı.
- **`buffer_append_integer` en küçük int'i yazar (2026-12-18, kullanıcı kararı, davranış değişikliği):**
  −2147483648 artık reddedilmez (eskiden tampona bir şey yazılmaz, `negation_overflow` günlüğü basılırdı);
  `-2147483648` yazılır. Büyüklük `~(n + 1) + 1` olarak, eksi alınmadan basamaklara çevrilir; değerin
  aralığı `int_of_llint(llint_of_any_int(n))` ile tipte. Öbür değerlerin baytları aynı;
  `workspace_contracts` negatif kenar durumlarını da sınar.
- **Formül başlangıcı ve kalem x'i 2^28 pikselde kesilir (2026-12-18, kullanıcı onaylı sınır türü):**
  Satır içi ve blok formülün pencere x'i ile satır içi formülden sonraki kalem x'i (`pen_x`) `MathX`
  (±16 * `PX_MAX`); ötesi `math_x` ile o sınırda durur. Formül içindeki yer (çizgiler 96 * `PX_MAX`'a
  kadar) eklendiğinde toplam `int`'e sığar; `iadd` kalktı. Sınırın altında çizim aynı.
- **Satır kırmada genişlik farkı 64 bitte (2026-12-18, kullanıcı onaylı sınır türü):** İki önek ilerlemesinin
  farkı `int` taşarsa eskiden süreç duruyordu; artık fark 64 bitte alınır, `int`'i aşan fark (şekillendirme
  böyle bir sözcük yazmaz) `int`'in en büyüğü, yani `ROW_WIDTH_MAX` piksel sayılır.
- **`ui_draw_border` x + w toplamını tipte ister; iki boyutluk tampon `buffer_make_for` ile (2026-12-18):**
  Kenarlığın sağ çizgisi `(x + w) - th`; bütün çağıranların toplamı derlemede sığıyor. `join2` ve
  kaydetme yolu iki boyutun toplamına yedek baytı `SZ_MAX`'ın altında ekler; üstünde `buf_make` süreci
  zaten durdurur (eskiden `iadd` durdururdu).
- **Boyanan bant ve çizgi yüksekliği `PaintHeight` (≤ 2^30) (2026-12-18, kullanıcı onaylı sınır türü):**
  `TextPaint.height`, `visual_draw_band` ve `visual_leaf_background` yüksekliği tipte sınırlı; büyük
  başlıkta çizginin bir piksel kalınlaşması 2^30'da durur. Tablo dolgusu `SZ_MAX`'ın ötesindeki konumda
  ve satır tablosu `SZ_MAX` baytı aşan satır sayısında `SZ_MAX + 1` ister: süreç, eskiden denetimli
  toplama/çarpmada durduğu gibi, şimdi tampon ayırmada durur (C-ARITH common 2 → 0, visual 3 → 0).
- **Yürüyen kalem yeri `PenPos` (±2^28) ortak; uygulamada denetimli toplamlar azaldı (2026-12-18, kullanıcı
  onaylı sınır türü):** Formülün `MathX`'i `foundation/pixel.sats`'teki `PenPos`/`pen_of` oldu; aynı
  tip yol izinin x'ini, belge başlığı ve ad ipucu satırlarının y'sini taşır (ötesi sınırda kesilir).
  `in_rect` kenar toplamını 64 bitte alır (eskiden `int` taşınca süreç dururdu). Kapalı sekme belleği
  ayarı 256 MB'ta durur; tipteki 3000 MB'ın 2047 MB'ı aşan kısmı (hiçbir ayar tutmaz) 2047 MB sayılır.
  `buffer_make_spare` arama yolu/özet tamponlarına yedek baytı `SZ_MAX` altında ekler; düğüm aralığı
  kopyasının yer ayırması 64 bitte. Öz testlerde yazı tipi açılışı sonucu artık yargıya katılır;
  bilerek atılan sonuçlara gerekçe yorumu yazıldı.

- **`ChoiceRejected` → `ChoiceDeclined` (kullanıcı kararı, 2026-12-18):** Birleştirme parçasında
  kullanıcının parçayı almama seçimi bir hata değil; eski ad ATS036'nın hata→sabit kalıbına
  takılıyordu. Yalnız ad değişti, davranış aynı.

- **Sessiz okuma hataları ve şekillendirme reddi artık günlükte (kullanıcı onayı, 2026-12-18,
  davranış değişikliği):** Okunamayan dosya üç yerde sessizce `false` oluyordu; şimdi kabuk
  `ingress_reject` satırını yazar: kayıtsız kopya karşılaştırması (`note_copy_check`, `next_copy`),
  görüntü başlığı koklaması (`image_head`, `not_image`) ve `note_open` öz testi (`note`,
  `selftest_failed`). Seçilen yol değişmedi. `visual_plan`'da şekillendirilemeyen satır yine 0 piksel
  çizilir ve tıklama sorgusu satır başını verir; ret artık `ReportShapedRefused` ile
  `event=visual_shaped status=rejected reason=plan_<neden> line=<satır>` olarak raporlanır (var olan
  kurucu yeterli olduğu için yeni kurucu eklenmedi). Reddedilen satır her çizimde yeniden denendiği
  için satır her çizimde bir kez yazılır. `EvRejected` kollarına günlük eklenmedi: `ingress` olayı
  reddederken zaten bir kez yazar.

- **Bellek hesabı `MemBytes` (kullanıcı kararı, 2026-12-18, onaylı tavan türü):** Önbelleklerin
  bayt hesabı (`native_text_analysis_memory_bytes`, `font_span_memory_bytes`, `VisualPlans`/
  `VisualParagraphs` toplamları, `doc_geometry_bytes`, gömü görünüm önbelleği) yeni
  `foundation/mem_bytes.sats`'teki `MemBytes` (0..2^62 llint) ile tipli; toplama 2^62'de durur,
  geri verilen pay toplamı 0'ın altına indirmez, dizi baytı 32 bitlik sayı × öğe boyu (çarpım
  lemmasıyla kanıtlı). Bütçeler 2^26 bayt olduğundan ulaşılabilir değerlerde sonuç aynı; eskiden
  taşma süreci durdururdu. C-ARITH render 7 → 0, `document` 225 → 219, `layout` 29 → 12,
  `native/text` 22 → 11, `text/span` 17 → 4.

- A7 `ui_workspace/visual`: dört `buf_append_at` (`fallback`, `wrap_projected_line`, iş kaydı metin kopyası ve
  `shape_record`) ui_common'ın `buffer_append_range_of` / `buffer_append_sized` kapısına taşındı; kapasite dışı
  (ulaşılamaz) aralıkta eskiden `event=buf_append_at status=rejected` basılırdı, şimdi ui_common'ın
  `buffer_append_range` günlük satırı basılır. `range_copies` 5 → 1 (`records_append`'in `buf_copy_range`'i kaldı).

- A7 application (ikinci dilim): `buf_set_len_checked` üç yerde (`clear_span_stripped`,
  `append_search_document`, `copy_node_span_here`) `doc_slice_buf` sonucuyla `buf_extend`e
  döndü; "uzunluk kapasitenin dışında" günlük dalları ulaşılamazdı, kalktı. Arama sayaçları ve
  ayar kaydırması için `saturating_sum` (64 bitte toplam, int uçlarında durur: eskiden taşma
  tanımsızdı); üst bar yüksekliği `px_nat_of_any` ile 0..PX_MAX'e (`(* clamp: *)`, ulaşılabilir
  değerlerde aynı). Kasa penceresinde taşan satır sayısı 64 bitte karşılaştırılıyor (sayıyı
  aşan satır artık taşma 0 sayılır, günlük aynı). Arama sonucu satırının metin aralığı 0..SZ_MAX
  dışındaysa çizilmez ve `reason=range_outside_limit` günlüğü yazılır (eskiden aralık tamponun
  dışına taşan satır tampon denetiminde reddedilirdi). Öz test kaydırma ortası 64 bitte;
  kaydırılamayan içerikte 0. `norm_range_*` önceki bayt durumunu `PrevByte` ile taşır.
  `plain_arith_calls` application 22 → 7, `airlock_int_calls` 2 → 0, `flag_params` 4 → 3,
  `capacity_branches` 3 → 0.

- A7 render: gömü önbelleği istatistiğinde belge sayısı `count_embeds` ile tipli sayılır ve SZ_MAX'ta
  durur (`(* clamp: *)`: bu kadar gömü bellekte tutulamaz; ulaşılabilir değerlerde sonuç aynı).
  Sekme döngüsü (`cycle_next`/`cycle_prev`) ve yeniden sıralama (`reorder_index`) adımları,
  onları koruyan karşılaştırma 64 bitte alınarak kanıtlı; kırpma yok.

- A7 application (bayraklar): `toggle_go`'nun `is_alt` bool'u `ToggleDepth` (ToggleShallow |
  ToggleDeep) verisi, `app_record_make`'in `sp`/`side_open` bool'ları `Toggle`/`Sidebar` oldu.
  Tıklama yürüyüşünün yazıp kimsenin okumadığı `hiti` ve her gezinme yolunun yazdığı `target_act`
  0 ile başlar; `pane_start_x`'te göreli y `px_nat_of_any(s.tb_h)` ile tipli çıkarma. Davranış aynı.
  `flag_params` application 2 → 0, `untyped_local_sentinels` 3 → 1, `plain_arith_calls` 1 → 0.

- A7 buffer_append_range: application dışındaki çağıranlar tipli değerlerle `buffer_append_range_of`
  (ya da `buffer_append_all` / `buffer_append_sized`) kapısına taşındı; davranış aynı, kırpma ve yeni
  airlock yok. application'ın 15 çağıranı da taşındıktan sonra iki `airlock_int`'li
  `buffer_append_range(dst, src, i: int, n: int)` sarmalayıcısı kaldırıldı (`airlock_int_calls`
  common 4 → 2).

- A8 config: `conf.dats` strict aritmetik. Anahtar bulma, sayı ayrıştırma, oturum ve vault tabloları
  tipli konumlarla çalışır; `ConfInt` taşıdığı sayının 32 bit aralığını tipte tutar, ayrıştırma
  kapısı yok ve `airlock_int`, `nat_ix` ya da `llint_of_any_int` kullanılmıyor.
  - Vault tablosu en çok `VAULTS_MAX` = 67 108 863 kayıt tutar (`(* clamp: ... *)`; 16 bayt kayıt
    tablosu `SZ_MAX`'ı aşmasın diye; ötesinde süreç zaten sonlanırdı). Ötesindeki kayıtlar yok sayılır.
  - Tipte imkânsız olduğu için silinen günlükler: `negative_key_length`, `negative_start`,
    `negative_position`, `negative_count`, `negative_vault_count`. `conf_vaults_json` artık hep `Some_vt`
    döner (`.sats` yüzü `Option_vt` kalır).
  - Anahtar uzunluğu çağıranın verdiği sabittir (`KEY_*_LEN`); ayarlar penceresinin anahtarlarının
    uzunluğu metnin kendi uzunluğuyla sınırlı tipli taramayla bulunur (`key_len_upto`).

- A8 os (vault_path, selftest_fixture, fs_buf): düz aritmetik ve `airlock_int` kalktı. `buf_len` zaten
  `Sz` olduğundan uzunluklar tipli kalır; pencere kopyaları `buf_append_range` (BufN, kanıtlı), metin
  eklemek `buf_push_cstr_range`. Ulaşılamaz iptaller (negatif `strlen`, negatif alt dizin sayısı,
  negatif tampon uzunluğu: üç `event=vault_path|vault_search` günlük satırı) ile onların `nat_ix`'i
  gitti. Dizin girdisi adı `BufN(NAME_BYTES)` olarak özelleşti (kapasite karşılaştırması yok);
  `take_path` kalan yol yoksa `at` yerine `n` döner (aynı davranış: `at >= n` boş alan). Fixture yol
  tamponu 512 baytla açılır (uzunlukların toplamı yok; tampon büyür). `read_owned` / `read_head`
  uzunluğu `buf_extend` ile verir (kapasite denetimi yok). `airlock_int_calls` os 6 → 0,
  `plain_arith_calls` 19 → 0, `checked_narrowing` 10 → 6, `capacity_branches` 4 → 0,
  `range_copies` 2 → 0, `ignored_signals` 4 → 0, `untyped_local_sentinels` 1 → 0; `vault_path.dats`
  `arith_strict.hats` ile (C-ARITH os 23 → 6, kalan 6 fs_buf'ın düz `int` uzunlukları ve `~1` değerleri).

- A8 `src/ingress`: tüm dosyalar `arith_strict`. Tek tamsayı kapısı `ingress_door.hats`'teki
  `ingress_int` (`airlock_int_calls` ingress 18 → 1): okunan bayt sayısı, tanıtıcı, `fs_size`,
  saat, RSS, pid, karakter ve X11 alanları, yani yalnız sistemden ya da kütüphaneden gelen sayılar
  oraya girer. `Watcher`'ın kayıt sayısı `WatchCount` (`0..WATCH_LIMIT`) olarak tiplidir, kapıdan
  geçmez. Tablo sözcükleri tutulan baytlarla denetlenir: sözcükleri yalnız biz yazarız, tutulan
  baytların dışını gösteren sözcük yol vermez (ulaşılamaz). Okuma tamponu bir kez ayrıştırılır: kayıtlar tipli
  ofset ve uzunlukla, uzunluğu tamponun sonunu aşan kayıt son kayıt sayılır (eskiden sonraki
  başlık denetimi aynı yerde dururdu); ad doğrudan tampondan yola kopyalanır. `missed` artık
  taşmayan bir bayrak (0/1; yalnız `= 0` sorulur). Ağaç yürüyüşü ve ağaç kopyası yakıt yerine
  `Budget`; `copy_steps` ikiye ayrıldı. Okunamayan başlık koklaması `Sniffed` verisi olarak
  döner (davranış aynı: görüntü değil). Davranış ve günlük metinleri aynı.

- A8 `mem`: `mem.dats`'teki 8 airlock kalktı; yüzler indeksli (`buf_make`, `buf_ensure`,
  `buf_resize`, `buf_clone`, `buf_set_len_checked`, `buf_append_at`, `buf_peek`, `buf_byte_is`,
  `buf_range_eq`, `buf_has_str_at`, `buf_push_cstr_range` sayıları `int(k)` alır). Negatif ya da
  sınır dışı değerler eskisi gibi içeride reddedilir; çağıran yalnız sayının adını taşır.
  `cstr_len` C dizgisini NUL'a kadar kendisi yürür (`c_strlen`'e güven yok), `SZ_MAX`'ta durur
  (`(* clamp: *)`: o boyda dizgi bellekte tutulamaz). Yeni `buf_push_cstr` bütün dizgiyi ekler;
  `buffer_append_string_range` kalktı. `buf_has_str_at`'in `ci` bayrağı iki yüze ayrıldı
  (`buf_has_str_at`, `buf_has_str_at_ci`).
- A8 `main`: tek çıkış. Koşu `RunSucceeded | RunFailed` döner, `exit(1)` yalnız `main0`'da.
  Başarısız koşuda örnek kilidi çıkıştan önce bırakılır (kilit kapanışı süreç çıkışının yaptığının
  aynısı). `lock_dir_path`'in bayrağı kalktı: dizin hazırlığı `config_dir_lock`'ta.
- A8 `os/fs_buf`: `text_file_read_max`/`text_file_read_head` sınırı indeksli alır; dosya boyu
  `fs_size`'tan bir kez `llint` üzerinden tiplenir; sonlandırıcı payı `with_terminator`'da
  (`I32_MAX`'ta pay eklenmez, okuma zaten sınırın üstündedir). `NeedFile`, `NeedHead`,
  `NeedSourceFile` sınır alanları indeksli; `MemoKey`'in düz `arg`'ı kullanıldığı yerde bir kez
  indekslenir.
- A8 `mem` çağıranları: `imax`/`iadd` ile kurulan kapasiteler prelude `max` ve `arith_*` ile;
  `job_path` ilk kapasitesi bir bayt küçüldü (tampon zaten `kapasite + 1` ayırır, yeniden ayırma
  olmaz). Arama sonucu kopyasının uzunluğu `span_length` ile 64 bitte hesaplanır; `int` dışına
  çıkan (ulaşılamaz) aralık eskiden `buf_append_at`'in "rejected" günlüğünü yazardı, şimdi hiçbir
  şey kopyalamaz. Satır tablosu `DOC_LINE_LIMIT`'i (2^28 − 1) aşarsa (ulaşılamaz) tablo kurulmaz,
  aynı `outside_capacity` günlüğü yazılır; `store_line_start` o sınırda `mem`'in `SZ_MAX`
  reddine gider (eskiden aynı ret 32 bit taşmasıyla gelirdi). `sfnt_be16/32`,
  `font_text_slice_source`, `glyph_context_arena_make`, `doc_is_line_hidden` düz `int`'i girişte
  bir kez indeksler (`llint_of_any_int`; yüzleri test çağıranlarıyla birlikte sonra tiplenir).
- A8 `core_runtime/kernel/workers`: dosya strict (`arith_strict.hats`), sistem çağrısı sonucu,
  yazmaç ve `pthread_create` indeksi aralık denetleyen `below`/`maybe_below`/`clamp_to` ile ya da
  çağrı yerinde `airlock_int` ile girer; süreci durduran tek yer `contract_halt_die` (ham halka API'sinin
  sözleşmesini bozan çağrı, tavanı aşan CAS çekişmesi, C test sürücüsünün havuz sınırını aşan
  boyutu; günlük metinleri aynı). CAS tavanı `Budget`, `pass`/`stolen`/`on`/`enabled`/`measured`
  bayrakları nullary veri türleri (`ScanPass`, `ClaimedFrom`, `CounterSwitch`, `CoreSample`; ayırma
  yok). CPU numarası yolu 1024 altı CPU için aynı baytları yazar. `sched_getcpu` 1024 ve üstünü
  dönerse ana CPU "yok" sayılır (eskiden sayı taşınır ama hiçbir kümede bulunmazdı; sonuç aynı).
  `lint` yazmaçları, sayaçları ve saatleri C'de tipsiz hücre: lint aritmetiği (35 çağrı) kontrollü
  kalır; kalkması için `kernel.cats`'te sınırlı hücre erişimcisi gerekir.
  `workers_set_wrap` ve `workers_set_search` bayrağı `Toggle` (çağıranlar `toggle_of` ile).

- A8 `core_runtime` ve `src` kökü: `event_loop_run` artık `loaded` almaz (tek çağıranı yazı motorunu
  başlatmış olarak çağırıyordu; ulaşılamaz yazı motoru başlatma kolu gitti), `trace` Toggle,
  `frame_trace` Toggle alır. Reddedilen olay `EventRoute` ile (RouteDropped) adlandırıldı.
  `config_load_choices` günlüklü, `config_load_choices_quiet` günlüksüz (bayrak yerine iki işlev).
  `application_run` vault'u `Option_vt(string)` alır, `Session` doğrusal veri oldu. `anth_u2i` silindi
  (`u_is_positive_int`: sıfırdan büyük ve int'e sığan uint, aynı sonuç). `ANTHRACITE_WORKERS` rakamları
  tipli okunur (`DigitCount`). `text_file_free` hata kolu `seen_int` ile gerekçeli tüketir. Kalanlar:
  `flag.sats toggle_of(bool)` (bool→Toggle dönüştürücüsünün kendisi), `workers.sats` iki bayrak (uygulama
  kernel/workers.dats'ta), `mem_live` (kernel `thread_stats_live` düz `int`), `anth_iand` StoredWord,
  `main0` `exit(1)` (bilinçli, tek çıkış).
- A8 `src/core_platform`, `src/core_render`, `src/effect`: `platform.dats` strict. X11 ve poll(2)
  sayıları (`XPending`, `poll`, seçim özelliği uzunluğu) `x_answer` kapısından bir kez okunur
  (`int_of_llint(llint_of_any_int(..))`, `checked_*` ve `airlock_int` yok); aralık dışı değer eskisi gibi
  `event=int_range` günlüğüyle en yakın değere iner. Sonucu işe yaramayan Xlib çağrıları
  (`x_close`, `x_destroy`, `x_free`, `x_flush`, `x_store_name`, `x_map`, `x_sync`,
  `x_make_current_drop`; C yüzü `int` kalır, `c_bindings` void'i reddeder) `x_done` ile adıyla
  tüketilir: `val _ =` kalmadı. `open_display` yeniden deneme sayısını tipte
  taşır (`k + a == OPEN_ATTEMPTS + 1`). `core_render` strict: toplu çizimdeki köşe sayısı
  `VertexCount` (`< 4096`; `push_slot` dolu partiyi boşaltıp 0 verir, `nvert` negatif günlüğü
  ulaşılamaz olduğundan kalktı), `render_clip_intersection` kesişim uzunluğu 64 bitte kanıtlı
  (`clip_overlap`: sonuç iki uzunluktan küçüktür, `airlock_i32` yok), float dönüşümlerindeki int
  toplam ve farklar double'da alınır (`f_sum`, `f_diff`; iki operand da double'da tam, sonuç int
  taşmasından arındırılmış aynı değer). `need_path_of` `buf_append_whole` ile kopyalar. Kalanlar:
  bayrak parametreleri `plat_own/plat_owns/plat_paste` çağıranları core_runtime ve application'da,
  `clip_apply`'in iki `isub`'ı için `rend_begin`/`rend_clip_push` sınırlı `Px` ister,
  `ingress_reject_in` günlüğü `effect`'ten ingress'e taşınmalı.
- A9 data_font/glyph ve opentype: iş bütçesi `remaining` artık `WorkLeft` (0 .. 2^28) tipli;
  `ot_layout_charge` ve kopyaları bütçeyi tipten alır. Sayaçlar (`matches`, `generation`, derinlik,
  `GlyphRunMeta.used/live/nextLigature`) `Sz` olur; toplamlar `glyph_count_sum` ile SZ_MAX'ta,
  bileşen toplamları `glyph_components_sum` ile GLYPH_COMPONENT_LIMIT'te, zincir sayacı
  `glyph_context_succ/pred/sum` ile int tavanında, yığın derinliği `deeper` ile SZ_MAX'ta durur
  (tavan sıkıştırması; ulaşılabilir girdide değer aynı). Depo, yığın ve çerçeve boyutu
  hesapları size_t'te yapılır. `glyph_window_node` içindeki ulaşılamaz `negative_slot` günlüğü
  tip gereği kalktı. Test girdileri tip sınırlarına çekildi: `glyph_window_rejections` içindeki
  INT_MAX aralık sayıları SZ_MAX oldu (aynı ret); pencere sınırları uint16 tipli olduğundan
  INT_MAX sınırlı pencere ayırma denemesi tipten ulaşılamaz oldu, test satırı kalktı.

- A9 data_ast: eski sarmalayıcı (`iadd isub imul idiv imod imax imin`, `buf_copy_range`,
  `buf_copy_to_ptr`) çağrısı kalmadı. Davranışı değişen yerler: sürüm ve ayrıştırma sayaçları
  (`counter_next`) `SZ_MAX`'ta durur, yazı sayacı da; kayıtlı bir sözcük (satır başı, kıvrım
  ofseti, kayıtlı düğüm konumu/bağı, kaynak sınırı) boyut aralığı dışındaysa `stored_value
  status=rejected` günlüğüyle 0 okunur (`doc_stored_size`, `doc_stored_offset`); `gap_copy_in` ve
  `slice_copy_to` kaynağın kapasitesini aşan kopyayı yapmaz ve aynı günlükle bildirir;
  `doc_wrap` boyut dışı önek/sonek uzunluğunu reddeder; `doc_slice_buf` kapasiteyi `SZ_MAX`'a
  indirir (aralık zaten `SZ_MAX`'ı aşamaz); `ast_fuzz` tohumu artık `0..I32_MAX` (negatif tohum
  yok); `doc_slice` (işaretçi yüzü) kalktı, çağıranı yoktu; `column_*`/`readable_col_*` `Px`
  alır. Ulaşılabilir girdilerde sonuçlar aynıdır.
- A9 `src/data_font` (raster, text, resources, native), `src/data_text`, `src/os`, `src/core_render`:
  eski sarmalayıcı çağrıları (`iadd isub imul idiv imod imax imin`, `checked_*`, `nat_ix`,
  `buf_append_at`) kalktı; yalnız `font_text_boundaries` ve `font_text_cache_build`'in iki
  `buf_append_at`'ı kaldı (uzunluğun kaynak kapasitesine sığması başka bir kapasite dalı ister,
  `capacity_branches` büyüyemez). Düz `int` toplam ve farklar 64 bitte tam alınır, sonra int aralığına
  tutulur (`data_font/private/font_i32.hats`, `data_text/private/text_i32.hats`: `i32_sum`, `i32_diff`,
  `i32_half_sum`; `(* clamp: *)`): int taşmasında eskiden süreç duruyordu, şimdi uca iner; gerçek bir yazı
  tipi bu uçlara ulaşmaz (CFF konumu 16.16 sabit noktada ±2^31, ±32768 birimin ötesi). `TextHit.distance`
  `llint` oldu (iki int'in farkı int'e sığmaz). `fx_round` 64 bitte tam (eski `ile(v, ~2147450880)` kolu
  aynı değeri verdiğinden kalktı). Ulaşılamaz bir değer aralığı kontrolü (`checked_nat/upto/flag`) yerinde,
  adlı ve günlükle kalır (`paragraph_end`, `hit_nat`, `external_flag`;
  `event=int_range` metni aynı); düz int'i bir kez 32 bit olarak tipleyen `int_of_llint(llint_of_any_int(..))`
  kullanılır. `source_grapheme_query` `nat_ix` yerine aynı kapıdan tipler; `font_text_slice_source` kaynağı
  indeksleyip kapasite karşılaştırmasıyla kanıtlı `buf_append_range` ile kopyalar (kapasite dalı sayısı aynı).
  `clip_apply`'in alt kenarı `scissor_bottom` ile 64 bitte alınır (`(* clamp: *)`).
- A9 `search` ve `ui_workspace`: eski sarmalayıcılar sökülüyor. `search/results/search_file_cache`:
  yol karması `PathHash` (`< 16777213`) ve `path_byte` (C baytı, tek airlock 0..255) üzerinden kanıtlı;
  kova doğal sayıdır (`arith_nmod`), ulaşılamaz `~1` nöbetçisi ve kova airlock'u kalktı; önbellek bayt sayısı `Sz`
  (`held_after`: bütçe aşılınca tüm önbellek düşer, yalnız yeni giriş sayılır; `released`: sayı hiçbir girişin boyutunun
  altına inmez, tabana 0). Yol uzunluğu kapısı `Sz` üstünü de reddeder (aynı günlük satırı). `search/parallel`: int toplamları
  64 bitte alınır ve int uçlarında tutulur (`saturating_sum/diff`, `chunks_wanted`; uç: iki int toplamı I32 dışında
  sarmazdı, süreç dururdu), `chunk_spread` `quotient` ile; `home_worker` kovası `runtime_count` + `arith_nmod`.
  `buf_append_at` yerine ui_common'ın `buffer_append_sized` kapısı: kapasite dışı (ulaşılamaz) aralıkta ui_common'ın
  günlük satırı basılır. `ui_workspace`: `imin/imax` prelude `min/max` oldu; `flush_checked_cell` adı `flush_scoped_cell`.
  Kalan: `visual/visual_wrap.dats` `records_append`'in `buf_copy_range`'i (kaynak kapasite sınaması `capacity_branches`
  sayacını 0'dan yükseltirdi).

- A9 taşma politikası (kullanıcı kararı, 2026-12-19): eski sarmalayıcılar taşmada süreci durduruyordu;
  yerlerine geçen toplam ve farklar 64 bitte tam alınıp int aralığının ucunda tutulur
  (`foundation/saturating.hats`: `saturating_sum`, `saturating_diff`, `half_sum_toward_zero`,
  `i32_clamped`). Bozuk bir yazı tipi artık editörü durdurmaz, koordinatı uçta kalır; arama toplamı
  2 GiB'te `I32_MAX`'ta durur. Dört ayrı kopya (`font_i32.hats`, `text_i32.hats`, `search_parallel`,
  `search_job.hats`) bu tek dosyaya indi.
- Kıvrım sözcükleri (`folds_edit_at`): eksi sözcüğü yalnız ikinci kaydırma (`fold_shift`) üretiyordu; BUG-051 ile o kalktı,
  sözcük her zaman `stored_size` kapısından geçer.
- A9 `data_font/opentype` (ikinci dalga): eski sarmalayıcı çağrısı kalmadı. GPOS işaret tablolarında
  sınıf × hedef (ve sınıf × bileşen) çarpımı 64 bitte tam alınır ve satırların tablo içinde bitmesiyle
  (`gpos_mark_rows`, `ot_rows_fit` ile aynı karşılaştırma) tipte kanıtlanır; ligatür grubu kayıtta
  bileşen başına çapa sayısını taşır (`floor` alanının yerinde, boyut aynı). Sorguda satır
  (`hedef*sınıf+sınıf`, `başlangıç+bileşen*sınıf+sınıf`, çift sınıfında `(c1*n+c2)*2`) 64 bitte tam
  alınıp int ucunda tutulur (`i32_clamped`): int dışına çıkan satır önceden süreci durdururdu, şimdi
  her önbelleğin ötesinde olduğundan eşleşmez (ulaşılabilir girdide değer aynı). `ot_optional_child`
  toplam ve farkı `saturating_sum/diff`. Ligatür grup toplamı `saturating_sum` (kapasite denetimi her
  gruptan sonra 2^28 altında tutar). Tip gereği ulaşılamaz iki günlük kalktı
  (`gpos_mark_anchors reason=negative_count`, `gpos_ligature_group reason=negative_anchor_count`).
  `ot_tag_of_string` C dizesi baytını bir kez tipler (`int_of_llint(llint_of_any_int(..))`), aralığı
  var olan yazdırılabilir sınamasından gelir; C sınırına güven eklenmedi.
- A9 `data_font/text` ve `opentype/shape`: `segment_tables` ve `fresh` kaynağı ödünç alıp
  `buf_append_range` ile kopyalar; sığmayan aralıkta eskisi gibi hiçbir şey kopyalanmaz, ama
  `event=buf_append_at status=rejected` satırı artık basılmaz (`fresh`'te ulaşılamaz: öncesinde
  `font_text_cache_prepare` uzunluğu kapasiteyle sınar; `segment_tables`'ta yalnız kırılım tablosu
  kaynak uzunluğundaki zorunlu kırılımı taşımazsa ve kaynak tam dolu ise ulaşılır, çözümleme bu
  konumu her zaman 5 yazar). `merge_segment`'in yerel tablo sınamaları tipten her zaman
  doğru olduğu için kalktı. `OtShapeContext.required` tipli `OtIndexOf` (düz `OtIndex` kalktı).
- A9 CFF kalır (kullanıcı kararı, 2026-12-19): fontconfig yedekleri (Arapça `:lang=ar` ve gömülü
  yüz düşerse sistem monospace) OTTO/CFF yüz getirebilir; bugün kabul edilip çizilir. CFF ayrıştırıcısı
  ve rasterleştiricisi silinmez, ret yoluna çevrilmez.
- A9 `core_runtime/kernel` (thread_stats): 64 bit sayaç aritmetiği kanıtlı
  (`foundation/arith64_strict.hats`: llint üzerinde `+ - * / %` airlock.sats'ın `llint_*` işlemleri,
  tipsiz llint üzerinde derleme hatası). İstatistik sözcükleri ±2^54'te okunur (`COUNT64_MAX`,
  `(* clamp: *)`; 128 satırın toplamı ve iki toplamın farkı 64 bite sığar, ulaşılabilir sayaçta değer
  aynı); evre çağrı sayısı 2^54'te durur. `thread_stats_live` int aralığı dışındaki canlı baytı eskiden
  32 bite kesiyordu, şimdi uca iner (`i32_clamped`); `performance_here` 2^31'in üstünü `I32_MAX` okur
  (eskiden kesiliyordu). Kalan iki denetimli işlem evre süresi ve toplamıdır (`PerfMark` düz `lint`).
- A9 `core_runtime/kernel` (workers): çekirdeğin bildirdikleri (sysfs/procfs metni, sysconf, ilgi
  maskesi, `getcpu`) yalnız doğrusal `KernelIo` kanıtıyla okunur; kanıtı yalnız `pool_start` ve
  `refresh_load` açar ve kapatır, her değer okunduğu tek kapıda tiplenir (`kernel_byte`, `kernel_read`,
  `kernel_cpu`, `cgroup_cpus`). Yazmaçlar sınıflarına göre tipli bağlarla yazılır ve okunur (bayrak
  0..1, havuz 0..32, zorlanmış boyut 0..33, parça 0..4096, tık ns 0..10^9, yükleme anı `Instant`, int);
  okuma aralık denetimi istemez (`c_cells_hold_their_writes`). Sayaçlar, saat ve tık toplamları kanıtlı
  64 bit aritmetikle (`arith64_strict`). Sınırlar (`(* clamp: *)`): ondalık sayı en çok 18 hane (eskiden
  de 18); L2 boyutu 2^50'de durur (pay değişmez); cgroup kotası `MAX_CPUS`'ta durur (havuz değişmez);
  tık farkı toplamı ±2^32 tık; işçi sayaçları ve CPU süresi 2^54'te durur; sayan yazmaçlar (iş, arama
  kuşağı) int uçlarında durur (eskiden 32 bite kesilirdi); saat `Instant`'a iner. Yeni görünür ret
  satırı: `event=cgroup_quota status=rejected reason=malformed fallback=no_limit` (cpu.max ne "max" ne
  pozitif kota/dönem: eskiden sessizce sınırsız). `sched_getaffinity` hatası artık atılmıyor, küme
  açıkça boşaltılıyor (davranış aynı).
- A9 `core_runtime/kernel` (arena): ofset, boyut, açıklık ve sayaç aritmetiği kanıtlı 64 bit
  (`arith64_strict`); yığın tablosu hücreleri (bump, bump sonu, segment, sonraki sayfa, sayaçlar, sınıf
  tablosu, terk edilmiş yığın yığıtı, iş parçacığının yığını) tipli (`c_cells_hold_their_writes`), okuma
  aralık denetimi istemez. Sınıf boyutları artık C tablosundan okunmuyor, ATS'te hesaplanıyor (değerler
  aynı). Bir adresin ofseti tek kapıda (`arena_off`) ayrılır. Davranış farkları (yalnız ulaşılmaz ya da
  bozuk girdide): 64 GiB'tan büyük ya da size_t 2^63 ve üstü (long olarak 0'ın altı) istek doğrudan libc'ye
  gider (eskiden büyük istek ayırma imlecini boşa ilerletip sonra libc'ye düşüyordu, 0'ın altı küçük
  sınıf 0 bloğu alıyordu); `calloc`'ta 2^63 ve üstü sayı ya da boyut NULL döner (eskiden denetimli çarpım
  ya da garip blok); önbellekteki bir segment başlığının açıklığı 0'ın altında ya da `SPAN_MAX`'ın üstündeyse
  mevcut `cached span header` durması (eskiden sessizce kullanılıyordu); serbest bırakılan büyük
  segmentin açıklığı 0'ın altındaysa kova 0 (eskiden de). Sayfa başlığındaki 0'ın altı sınıf baytı
  `(* clamp: *)` ile ilk sınıf okunur (eskiden de). Rezervasyon boyutu ve işleme düzeyi `lint` kalır
  (`ArenaConfig.reserve_cap` düz `lint`): kalan denetimli işlemler `reserve_bytes`, `arena_init`,
  `commit_steps` ve `arena_stat` toplamı (8).
- A9 `data_font/opentype` (S4, üçüncü dalga): kodun kendi değişmezinden gelen dört ulaşılamaz yol tipte
  kanıtlandı. (1) `gsub_single`: dizi kodlamasında kapsam toplamı ile dizi sayısının eşitliği ayrıştırmada
  sınanıyordu ama tipte yoktu; `GsubSingleEncoding(bool)` ve `~e || c == t` ile tipe girdi, yuva
  `ot_coverage_slot_bound_at` ile alınır (sorgu başına yine tek kapsam araması), `event=gsub_single
  reason=glyph_outside_table` satırı kalktı. Ulaşılamaz: liste kapsamında dizin sayının altında, aralık
  kapsamında her satırın başlangıç dizini ayrıştırmada akan toplama eşit sınanır; yalnız bu ulaşılamaz
  durumda sonuç "eşleşti, glif aynı" yerine "eşleşmedi" olurdu. (2) `gpos_mark_ligature`: bileşen
  çapa toplamı 0'dan başlayıp doğal sayılar ekler ve her gruptan sonra kapasite sınamasından geçer;
  `ot_anchor_cache_capacity` artık kabulde sayının doğal olduğunu tipte söyler, toplam `AnchorTotal`
  (0..I32_MAX), `event=gpos_mark_ligature reason=negative_anchor_count` satırı kalktı. (3)
  `ot_item_variation_region`: çadır ve ağırlık ölçekleri (`x * 65536 / d`, `x < d`; `a * w / 65536`,
  `a, w <= 65536`) 64 bitte tipli bölümle 0..65536 kanıtlı (`quotient_le/lt`), `fixed16_of`'un
  airlock'u ve ulaşılamaz iki dalı kalktı; `peak = start` ve `finish = peak` dalları da tipten
  imkânsız (çağıran `start <= c < peak`, `peak < c <= finish` sınar). (4) `ot_item_variation_data`:
  delta toplamı sütun başına en çok 2^31 birim, 65535 sütunda 65535 * 2^31; yuvarlanmış bölüm 2^31'in
  altında kanıtlı, `round_fixed16`'nın airlock'u ve her zaman yanlış iki sınaması kalktı. Ulaşılabilir
  her girdide değerler ve günlük satırları aynı.

- A9 M003 (`tools/lint/ats_modules.py`): `src/foundation/` altında bildirilen `$` adlı şablon
  kancaları (ör. `bsearch_rows$order`) başka modülde gerçeklenebilir; kapanışsız ortak şablon
  parametresini böyle alır, yüz atlatma değildir. İstisna yalnız bu; tablo satırı eklenmedi.

- A9 `core_runtime/kernel` (evre zamanlayıcısı): `PerfMark` artık `Instant` aralıklı `llint`
  (`[t:nat | t <= INSTANT_MAX] llint(t)`); çekirdeğin saati tek yerde (`kernel_clock_now`,
  thread_stats; işçi havuzu da onu kullanıyor, yerel kopyası kalktı). Evre tablosunun üç sözcüğü
  (toplam, çağrı, en uzun) tipli hücre (`Count64`, `c_cells_hold_their_writes`); evre süresi ve
  toplamı kanıtlı 64 bit, ikisi de 2^54 ns'de (208 gün) durur (`(* clamp: *)`; eskiden toplam
  2^63'te denetimli işlemle dururdu). thread_stats'ta denetimli işlem kalmadı (C-ARITH 2 → 0).

- A9 `core_runtime/kernel` (arena rezervasyonu): `ArenaConfig.reserve_cap` tipli
  (`[v:nat | v <= 68719476736] llint(v)`; kabuk 64 GiB üstünü zaten sınıra indirip günlüğe yazıyordu).
  Rezervasyon boyutu ve işleme düzeyi tipli kök hücreleri (`Reserve`, en çok tablo açıklığı;
  `c_cells_hold_their_writes`); rezervasyon, işleme adımları ve segment yuvarlaması kanıtlı 64 bit.
  Rezervasyon tablo açıklığını aşamadığından `arena_off`'un ayrı 64 GiB sınaması kalktı ve
  `free outside the arena` durması tipten ulaşılamaz oldu (silindi: serbest bırakma adresin ofsetini
  bir kez alır, dışarıdaysa libc'ye verir). `small block outside the arena` yalnız uzak serbest
  listesinin blok belleğinden okunan bağında kalır (arena belleği, okunduğu yerde denetlenir);
  `usable` yolunda tipten ulaşılamaz. Kalan tek denetimli işlem `arena_stat` toplamı.

- A9 `core_runtime/kernel` (`arena_stat`): yüz `llint` döndürür (eskiden `lint`; C ABI'de aynı 64 bit,
  test bildirimleri `long long`). Yığın sayaçlarının toplamı `Count64` okumalarla kanıtlı (128 × 2^54
  sığar); değerler aynı. Arena'da denetimli işlem kalmadı.

- A9 `core_runtime/kernel` (işçi yüzü): iş türü tipli (`WorkerKind = natLt(2)`;
  `workers_submit/take/has_result`). ATS çağıranları türü işin statik indisinden
  (`worker_jobs.sats`, kernel.cats'in tek satırlık kutusu) ya da `WORKER_JOB_*` sabitinden verir;
  `submit kind` ve `take kind` durmaları ile `has_result`'ın tür sınaması tipten ulaşılamaz, silindi.
  C sürücüsü (`kernel_stress_contracts.c`) yalnız 0/1 verir. `workers_chunk_bytes` 1..2^19 tipli
  döner; işçinin parça hücresi tipli (`k_chunk`, yarım L2 payı, `c_cells_hold_their_writes`).
  İşçi ve parça numarası parametreleri tiplenmedi: çağıranları (src/search, src/ui_workspace) düz
  `int` taşıyor ve havuz 32'den küçük olabildiğinden `submit target`/`take target`/park durmaları
  tipli olsa da kalırdı.
- A9 `data_font/glyph` (S4, üçüncü dalga): kodun kendi değişmezinden gelen altı ulaşılamaz ret yolu
  tipte kanıtlandı. (1) `glyph_substitution_stack_cycle` ve `_rebase`: derinlik tek çağıranda
  (`glyph_substitution_engine_enter`) motorun `Sz` çerçeve dizini; yüz `depth: Sz` aldı, iki
  `reason=negative_depth` satırı kalktı. (2) `glyph_context_arena_insertion_valid`:
  `GlyphContextInsertion.added` her yerde 0 ya da `k - 1` (`k >= 1`, Multiple dizisinin boyu); alan
  `[a:nat] int(a)` oldu, `event=glyph_context_insertion reason=negative_added` kalktı. (3)
  `glyph_run_make`: kapasite her çağıranda doğal (üretimde `scalar_count`, testlerde sabit ya da
  `n >= 0` sınanmış boy); yüz `{c:nat} int(c)` aldı, `event=glyph_run_make reason=negative_capacity`
  kalktı (test çağrı satırları ve iki test yardımcısının tipi buna göre). (4)
  `glyph_position_lookup_graph_nested`: bütçe `WorkLeft` (doğal), `negative_live_count` günlüğü ve
  tek kullanıcısı `glyph_position_live_log` kalktı. (5) `glyph_position_mark_component`: bileşen
  `GlyphComponents` (doğal), `reason=negative_component` dalı kalktı. Ulaşılabilir kalanlar:
  `glyph_run_reserve` negatif kapasite (test `~1` ile sınar) ve `glyph_context_arena_node` negatif
  dizin (çağıranın değeri `OtContextAction.position`, opentype yüzünde düz `int`; testler de düz `int`
  verir). Ulaşılabilir her girdide değerler, günlük satırları ve sıraları aynı.
- A9 atlas yüklemesi boşaltmıyor (`rend_tex_sub_r8`): yeni glif, son sıfırlamadan beri paketlenen tüm
  kutuların sağında (iki piksel boşlukla) ya da en uzunlarının iki piksel altındaki yeni satırda boş bir
  kutuya yazılır; kuyruktaki bir dörtgen yalnız kendi kutusunu ve doğrusal süzmeyle en çok bir texel
  ötesini okur, yani yazılan texel'leri hiçbir bekleyen çizim okumaz. Kutuları yeniden kullanan atlas
  sıfırlaması (`reset_atlas`) önce boşaltır, yeni doku `rend_tex_r8` içinde boşaltılır. Kuyruk aynı
  sırayla ve aynı dokuyla sonra çizilir: pikseller bit bit aynı. Bütçe: ilk karede `gl_flush_calls`
  sınırı 120 → 6 (bugün 2; 119 idi), `warm_scroll_wheel` `heap_allocs` p95 sınırı 800 → 750 (bugün 290).

- A9 örtük değişmez denetimi (2026-12-19): "her `int(i)` değerinin indeksi int32 aralığındadır"
  (`ADD_FITS`/`SUB_FITS` işaret durumları, `llint_of_any_int`). g0 daraltma (`g0uint2int_*`,
  `g0int2int_lint_int`, C dönüşü `int`) indeks taşımaz: değişmezi bozmaz, yalnız değeri sessizce
  32 bite kesebilir. Değişmezi bozan tek biçim, indeksi geniş tipten olduğu gibi alan g1 dönüşümüdür
  (`sz2i`/`g1uint2int_size_int` ile `size_t(n)` → `int(n)`, `n` sınırsız). Sınıflar: (a) tipte
  kanıtlı; (a*) tipte değil ama yapıca sığar (sabit, bayt, maske, `sizeof`); (b) çalışma anında
  denetimli ya da görünür ret; (c) denetimsiz. `--list-narrowing` 192 yer:

  | Tür | Yer | Sınıf |
  |---|---|---|
  | `int_of_llint` | 95 | (a) |
  | lint/llint→int | 18 | (b) 15 (`airlock_i32` abort 14, `stamp_size`); (c) 3 |
  | size_t→int | 26 | (a) 5 (dize sabiti ya da tipte sınırlı uzunluk; `path_add` bu dilimde); (a*) 13 `sizeof`; (b) 2 (`mem_array_bytes`, `mem_bytes_array`); (c) 6 |
  | uint→int | 11 | (a*) 10 (maske, bit işlemi); (c) 1 |
  | double→int | 2 | (b) `anth_d2i` uçlara kırpar (NaN C'de tanımsız) |
  | C `(int)` | 40 | (a*) bayt/uint8/uint16 hücre, `read`/`write` ≤ n, int'ten gelen intptr, `sig_atomic_t`, keysym aralıkları, gömülü yazı tipi boyu; (b) `anth_size` (> INT_MAX → −1), `tv_nsec`, kıvrım kaydı, `airlock_i32` |

  Listenin kaçırdıkları: `c_strlen` (`mac#strlen`, C'de örtük size_t→int; ~65 çağrı, çoğu
  `ui_workspace` ve öz testler) (c, değer düzeyi; C sınırı güveni reddedildiği için çağıranlar
  sınar); indisli C dönüşleri (`k_*` hücreleri `c_cells_hold_their_writes`, `birth_attr_get` −1..1
  `boundary_c`, `byte_nat`); `airlock_string` ve `embedded_*_at_c`'nin `[n:nat] string(n)` dönüşü
  (sınırsız `n`, aşağıdaki (c)'lerin kaynağı); `$extval(int, …)` yalnız C int sabitleri (a*).

  (c) listesi: (1) `[n:nat] string(n)` üzerinde g1 `sz2i`, değişmezi tipte bozar (gerçekte uzunluk
  < 2^30: `Buf` ≤ `SZ_MAX`, sabit tablolar): `data_ast/syntax/ast_dump.dats` `dump_str`,
  `data_font/resources/font_catalog.dats` (3), `ui_workspace` `buffer_preserve.hats` `ends`/`ends_ci`;
  çözüm `size_t` olarak `SZ_MAX` ile karşılaştırıp sonra daraltmak ya da yüze `n <= SZ_MAX` koymak.
  (2) `ingress.dats` `tick_of`: `g0int2int_lint_int` `ingress_int`'ten önce keser, 2^32 s üstü okuma
  reddedilmez (136 yıl çalışma; ulaşılamaz). (3) `search/ix_build.dats` `stamp_mtime`: mtime 2038
  sonrası kesilir (yalnız eşitlik damgası). (4) `workers_queued`: `tail - head` uint farkı; yalnız
  üretici (ana iş parçacığı) çağırdığı için halka protokolüyle 0..256, tipte değil; düzeltmek yeni
  durma ya da kırpma ister, çekirdek davranışı değişmesin diye kaldı. (5) `c_strlen` (yukarıda).
  Bu dilimde düzeltilen: `core_runtime/kernel/workers.dats` `path_add` (uzunluk `size_t` olarak
  `PATH_BYTES` ile karşılaştırılıp sonra daraltılıyor; eskiden 2^31 üstü uzunluk negatif int olup
  sınamayı geçebilir ve `k_path_put` taşabilirdi). Atanan dizinlerde (`core_runtime`,
  `core_platform`, `os`, `main.dats`, `effect`, `core_render`) başka (c) yok (`main.dats` kilit
  soneki dize sabiti: `string(14)`, (a)).
- A9 `search` katalog zamanı (2026-12-19): not kataloğunun değişiklik zamanı artık 32 bitlik kayıt
  sözcüğü değil, kaydın yanındaki `llint` dizisi (`ix_file_mtime`, stat saniyesi bütün). Eskiden
  `g0int2int_lint_int` 32 bite sessizce kesiyordu; bugün yeniden taranan her not yine yeniden
  taranıyor (eşitlik bütün değerde), 2038 sonrası zamanlar da doğru karşılaştırılıyor. Katalog
  yalnız bellekte (diske yazılmıyor); kayıt 32 bayt kaldı, 3. sözcük boş. Boyut sözcüğü değişmedi
  (2 GiB üstü yine `-1`).
  **K13 ile kalktı (2026-12-22):** zaman yalnız hiç okunmayan `state` alanını yazmak için tutuluyordu; dizi ve
  `ix_file_mtime` silindi, kayıt 12 bayt (yol konumu, yol uzunluğu, boyut).

- **`c_strlen` tipli uzunluk yüzü (kullanıcı kararı 2026-12-19):** `c_strlen`'in düz `int` dönüşü yerine
  uzunluk `size_t` olarak okunur ve `SZ_MAX` ile karşılaştırılır; sınırı aşan dize görünür biçimde reddedilir
  (günlük satırı + çağıranın ret yolu), sığan uzunluk tipte `[n:nat | n <= SZ_MAX] int(n)` döner. Yeni C değer
  güveni yok: C yalnız `strlen`'i verir, sınır ATS tarafında sınanır. Ulaşılabilir girdide davranış aynı.
  Kapanış (A9, 2026-12-19): "görünür ret" günlük satırıyla değil tipte: `strlen_of` sonucu
  `StrlenResult` (sığan `Sz` ya da `SZ_MAX + 1`; boyut olarak ancak `strlen_fits` dalında kullanılır), her
  çağıran sığmayan kolu kendi ret yoluna bağlar; sessiz 0 yok, yeni günlük yok, kabuğa taşıma yok
  (ayrıntı aşağıda "`strlen_of` sonuç tipi").
- **Bağlam eylemi konumu tipli (A9, 2026-12-19):** `OtContextAction.position` `natLte(65535)`
  (değer `ot_u16_row` ile okunan 16 bitlik sözcük); `glyph_context_arena_node` dizini `Nat` alıyor.
  Kalkan `reason=negative_index` günlüğü ulaşılamazdı: tek kaynak çağıran
  (`glyph_substitution_engine_actions`) konumu 0..65535 sözcükten veriyordu, testler sabit ya da
  0'dan artan dizin veriyordu. Ulaşılabilir her girdide davranış aynı.

- **Gömülü yazı tipi listesinde dize uzunluğu (A9, 2026-12-19):** `font_catalog.dats`'ın üç
  `sz2i(string1_length(..))` yeri `embedded_length` ile değişti: uzunluk önce `size_t` olarak
  `SZ_MAX` ile karşılaştırılıyor, sonra daraltılıyor (§9 (c) listesinin (1)'i, `font_catalog`
  kısmı kapandı). Tablo dizeleri kısa sabitler; `SZ_MAX`'ı aşan bir dize (ulaşılamaz) boş
  listelenir (eskiden negatif int'e kesilirdi). Ulaşılabilir girdide davranış aynı.

- **`img_load` → `ImageOutcome` (A9 ortak yüz):** Görüntü yüklemesi artık günlük yazmıyor; yüksüz
  `ImageOutcome` (`OutcomeStored`, `OutcomeUnread`, `OutcomeRejected`, `OutcomeRejectedBmpHeader`,
  `OutcomeRejectedPngStream`) döndürüyor, `path` parametresi kalktı. Çizim yükü `ReportImageLoad`
  raporuyla bildiriyor; kabuk (`render_effects.dats` `image_outcome_log`) satırları aynı metin ve
  sırayla yazıyor: `app_draw` karenin raporlarıyla, `render_prepare` geçişlerin sonunda (öbür raporlar
  orada eskisi gibi düşer), öz test `image_selftest_log` ile. Satırdaki `[dosya.c:satır]` artık
  `render_effects_dats.c`; uygulamada satırlar yükleme anında değil karenin sonunda basılıyor. Yükün
  tuttuğu görüntü `img_present` ile soruluyor; öz testte her yükleme kendi yükleyicisine yapılıyor.
  `decoded_sizes` (yalnız test/iz araçlarının `decode_png/bmp/jpg` yüzleri) ret satırını kendisi
  basmaya devam ediyor: `img_diff` izi bu satırı bekliyor (`pure_effect_calls` `src/data_image` 3 → 1).

- A9 `doc.sats` ortak yüz: `doc_node_start_at/end_at` `DocPos` (`[p:nat | p <= DOC_TEXT_MAX]`) döner;
  `doc_node_add` `st`/`en`, `doc_node_close(_at)` `en` `DocPos` alır, `doc_set_at` bu iki alana
  yazamaz. Düğüm tablosu ham sözcük olduğu için okuma `stored_pos` ile tipe girer (`(* clamp: *)`:
  her yazım bir `DocPos`, kırpma değeri hiç değiştirmez; etki `<!ntm>` kaldı, günlük yok).
  `doc_node_add`'in `st < 0` dalı tipe geçti; kayıtlı düğüm kopyası (`bsearch_resync`
  `shifted_node_add`) aynı ret sırasını (başlangıç < 0, bitiş <= başlangıç, bitiş metin dışı)
  çağrıdan önce uygular. Ayrıştırıcı konumları `DocPos`/`t <= DOC_TEXT_MAX` ile tiplendi.
  `doc_slice_buf` dönüşü `[k <= max(cap, 0)]`. Ulaşılabilir her girdide düğümler, günlükler aynı.

- A9 `doc.sats` sonuçları: `ast_dump` `dump_int` yalnız `DocPos` alır (yazdığı her sayı düğüm
  konumu); eksi dal ve `event=ast_dump status=rejected reason=int_not_negatable` satırı tipte
  ulaşılamaz olduğu için silindi, rakamlar `int` ile (`arith_ndiv/nmod`) yazılıyor. `dump_str`
  uzunluğu önce `size_t` olarak `SZ_MAX` ile karşılaştırıyor. `editing` `line_query` satırı
  `doc_text_range` ile alıyor (aynı baytlar; `buf_set_len_checked` kapasite dalı kalktı).
  `fold_region_build` ret nedenlerini (`FoldRejections`, oluş sırasıyla) veri olarak döner; satırları
  belge zinciri (`doc_compute_foldability`, yapımdan hemen sonra) aynı metin ve sırayla basar.

- A9 `data_ast/selftest`: `ast_selftest` artık `doc_selftest` içinden değil kabuktan
  (`core_runtime/selftest.dats`, `doc_selftest`'ten hemen sonra) çağrılıyor; başarısız denetimler
  (`AstGoldenMissed`, `AstFuzzMissed`) kayıt olarak dönüyor, `ast_fail=...` satırlarını kabuk aynı
  metin ve sırayla basıyor. `ast_fuzz` eksi adım sınaması değişmedi.
- **Yazı tipi bayt ve konum aritmetiği kanıtlı (A9, 2026-12-19, C-ARITH):** GPOS/GSUB grafik ve
  arama tablolarının iş bütçesi bayt hesabı (`*_bytes`, `*_charge`, kalan bütçe) `MemBytes`
  (`foundation/mem_bytes.sats`) oldu: sayaç çarpı tip boyu `mem_bytes_array`, toplam `mem_bytes_add`,
  bütçeden düşüm kanıtlı fark. Toplam `MEM_BYTES_MAX`'ta (2^62) durur (onaylı tavan; hiçbir sayaç
  oraya yaklaşmaz, eskiden 2^63'te süreç dururdu). Glif konum kalemi (`GlyphPositionOrigin`) ve
  işaret yürüyüşü toplamı `GlyphWalkSum` ile tiplendi (en çok SZ_MAX düğüm × 2^31, 2^61'in altı);
  `glyph_position_checked` int aralığı denetimini tipli 64 bit değerde yapar. Arama grafiği hücre
  haritasında hücre sayısı `l * w` 64 bitte alınır; int hücre sayısına eşit değilse harita boş
  kurulur (eskiden çarpım int'i taşarsa süreç dururdu; sığa denetimi `l * w * 12 <= 2^28` olmadan
  haritayı hiç kurmadığı için ulaşılamaz). Ulaşılabilir her girdide değerler ve günlük aynı.

- A9 `data_font/opentype/tables`: `ot_u16n`, `ot_u32n`, `ot_s16n`, `ot_child_n` silindi; tüm çağıranlar kanıtlı
  ikizlere (`ot_u16_at`, `ot_u32_at`, `ot_s16_at`, `ot_child_at`) taşındı (yaklaşık 170 çağrı yeri, hepsi
  `src/data_font/opentype` ve `tests/font`). İkizlerin istediği `o + l <= SZ_MAX` kanıtı iç işlevlerde imza
  koşulu olarak taşınır; ortak yüzlerde (dışarıdan çağrılanlar, `OtChildOf(n)` taşıyan kayıtlar) `BufN(n)`'in
  tipi zaten `n <= SZ_MAX` der, bu yüzden girişte `val cap = bufn_capacity(b)` kanıtı açar (ortak `.sats`
  imzaları değişmedi). `ot_u16_row`/`ot_child_dyn` aynı koşulu imzada ister. Ulaşılabilir her girdide davranış
  ve günlük aynı. C-ARITH `opentype/tables` 4 → 0.
- **`c_strlen` tipli uzunluk yüzü uygulandı (A9, 2026-12-19):** `os/cstr.sats`: C yalnız
  `c_strlen_size` (`mac#strlen`, `[n:nat] size_t(n)`; doğalsallık size_t'nin işaretsizliğinden, değer
  sınırı güveni yok) verir. Tek karşılaştırma `strlen_fit` makrosunda: uzunluk size_t olarak `SZ_MAX`
  ile karşılaştırılır, sonuç verisi `StrlenFit = @{fits, length: Sz}`; sığmayan dize `fits = false`,
  `length = 0` döner ve çağıran kendi ret yolunu seçer. `strlen_sz` yalnız `.length`'tir (ret yolu boş
  dize olan çağıranlar için). Yardımcı işlev değil makro: şablon gövdesi başka modülden
  `staload _` ile alınamaz (M001), bağlanacak yeni bir `.dats` her test hedefine eklenmeyi isterdi;
  makro tanım dosyasının (strict olmayan) işleçleriyle açılır. Yardımcı saf ve günlük yazmaz:
  çağıranların çoğu saf çekirdekte (ATS024); ret görünürlüğü `fits` verisidir. Taşınan 132 çağrı
  (78 dosya). Kalkan ulaşılamaz dallar: `native_text_assets_paths` `reason=negative_length` günlüğü
  (sığmayan kök boş yol verir, yükleyici reddeder), `font_sources` `reason=negative_length`
  (sığmayan yol hiçbir şey eklemez), `search_file_cache` `reason=negative_path_length` ve `Option_vt`
  kutusu (sığmayan yol önbelleği atlar), `tools/script/text_scan` `reason=negative_token_length` +
  durma (sığmayan belirteç bulunmaz), `page_down_select` `text_ix(SZ_BOUND, ..)` kapısı, öz testlerde
  `tab_ix`, testlerde negatif uzunluk durmaları ve `airlock_int/airlock_pos` sarmaları. Son düz
  çağıran `ot_layout_tags.dats` `strlen_sz(text) != 4` oldu ve eski düz `c_strlen` silindi. Ulaşılabilir girdide davranış aynı.

- **`opentype/position` C-ARITH 0 (A9, 2026-12-19):** `OtFilledTable` kurucusu `n <= SZ_MAX` taşır.
  `ot_value_cache_capacity` / `ot_anchor_cache_capacity` artık `OT_WORK_BUDGET / sizeof` bölmesi yerine
  sabit tavanla (`OT_VALUE_ROWS_MAX = OT_WORK_BUDGET / 176`, `OT_ANCHOR_SLOTS_MAX = OT_WORK_BUDGET / 112`)
  karşılaştırır, çünkü çözücü `sizeof > 0` bilmez. Kabul/ret aynı. Bağ: `OtValueInfo` ya da `OtAnchorSlot`
  düzeni değişirse tavan kendiliğinden kaymaz; `gpos_pair_stress_cases` `row_limit` ve `gpos_anchor_cases`
  `slot_limit` boyutu ve tam bölümü sınar, düzen değişince kırılır ve sabit elle güncellenir.
- A9 `data_ast/document` uzunluk yüzleri: `doc_wrap` ve `tabs_wrap` önek/sonek uzunluklarını `Sz`
  alıyor (çağıranlar zaten `strlen_sz` ya da sabit veriyordu). `page_down_select` içindeki
  `text_ix(SZ_BOUND, ..)` kapısı ve `event=stored_value status=rejected reason=beyond_size
  field=wrap_prefix|wrap_suffix` satırları tipte ulaşılamaz olduğu için silindi; kullanılmayan
  `SZ_BOUND` makrosu kalktı. Sarmanın önek/sonek eklemesi `doc_insert_core` (eksi uzunluk dalı) yerine
  doğrudan `doc_insert_at` ile yapılıyor (aynı tampon, aynı baytlar). `doc_insert(d, p, n)` `int`
  kaldı: `size_limit_abort` testi `doc_insert`'e 2^30 ve I32_MAX verip sürecin `buf_make`'te
  durduğunu sınıyor; `n: Sz` bu testi derlenmez kılar (test değişikliği kullanıcı kararı).

- A9 `data_ast/document` `doc_insert_buf` uzunluğu `Sz` (bütün çağıranlar zaten `buf_len` ya da sabit
  veriyordu; `incremental_parser_contracts` dilimin `buf_len`'ini veriyor, aynı sayı).
  `doc_insert_core` ve içindeki eksi uzunluk dalı kalktı: `event=doc_insert status=rejected
  reason=negative_length` satırı artık yalnız `int` uzunluk alan `doc_insert`'te (C adres aralığı
  kapısı), aynı metin ve aynı sırayla (önce `OpBreak` kaydı, sonra satır); eksi uzunlukta artık boş
  bir tampon ayrılmıyor. `doc_insert` aralığı bir kez sahipli tampona kopyalar ve tamponun `buf_len`'ini
  (bir `Sz`) `doc_insert_buf`'a verir; SZ_MAX ötesi uzunluk eskisi gibi `buf_make`'te süreci durdurur.

- **Belge aritmetiği kanıtlı (A9, 2026-12-19, C-ARITH `data_ast/document` 161 → 2):** `doc.dats` birimi
  `gap_nodes.hats`'ın başından sonuna `foundation/arith_strict.hats` ile derleniyor; düğüm ve metin
  yürüyüşleri sınırı imzada (`n <= DOC_NODE_MAX`, `t <= DOC_TEXT_MAX`, `m <= SZ_MAX`) ya da
  `doc_bounds` ile alıyor, `~1` sabitleri kanıtlı. Ekleme zinciri (`doc_insert_at`, `gap_put`,
  `gap_insert`) uzunluğu `<= SZ_MAX` taşıyor. Onaylı tavanlar (ulaşılamaz): düğüm derinliği `MAX_NODES`'ta
  durur (derinlik düğüm sayısının altında kalır); büyüyen boşluk tamponu isteği `t + n` I32_MAX'ın 64
  altını geçerse 64 yedek bayt eklenmeden istenir (eskiden int toplamı süreci durdururdu; şimdi
  `bufn_make` aynı isteği SZ_MAX ötesi diye durdurur). Satır sözcüğü okuması `4k + 4 <= m` yerine
  `k < m / 4` (aynı koşul). `visual_prefix_open` satır sayısını tipli alıyor (çağıran 2^28 sözcük
  sınırını zaten denetliyordu); `event=visual_index status=rejected reason=negative_rows` satırı tipte
  ulaşılamaz olduğu için silindi. Kalan 2 çağrı `word_store`'da (`gap_nodes.hats` başı, strict
  bölgenin dışında): satır indisi tipte yalnız `LINE_SCAN_MAX`/`LINE_COPY_MAX` ile sınırlı, `4k + 4`
  oda hesabı kanıtlanamıyor. Ulaşılabilir her girdide davranış ve günlük aynı.

- **`data_font` C-ARITH 0 (A9, 2026-12-19):** dokuz satır (`resources`, `text/run`, `native/text`, `text`,
  `text/span`, `raster`, `sfnt`, `glyph/position`, `glyph/substitution`) sıfıra indi. Ulaşılamaz yollardaki
  farklar: `font_mod` en küçük int için eskiden duruyordu, artık `m - 1 - ((-a - 1) mod m)` ile doğru
  sonuç veriyor; `ppem` 1'in altındaki bölen için (çağıranlar hep pozitif verir) eskiden duruyor ya da
  negatif bölüm veriyordu, artık 1 veriyor; `font_text_boundaries` SZ_MAX'ı aşan uzunluğu (Buf en çok SZ_MAX
  bayt) `reason=length_past_size` ile eksi uzunluk günlüğünün tek çağrısından reddediyor; ikinci derece eğri
  orta noktaları, `pix_x/pix_y` kaydırması ve koşu kalemi taşmada durmak yerine
  `foundation/saturating.hats` ile tutuluyor (koordinatlar 2^29 ile sınırlı, ölçümden geçmiş koşuda taşma
  yok). Koşu ilerleme toplamı `GlyphWalkSum(k)` ile tipli. Bellek bütçesi bölümleri sabit boyuta bağlandı:
  `GLYPH_POSITION_LOOKUP_FRAME_BYTES = 64`, `GLYPH_SUBSTITUTION_FRAME_BYTES = 80`,
  `GLYPH_SUBSTITUTION_COLUMN_BYTES = 120` (GlyphCore 64 + GlyphLinks 16 + GlyphPosition 40); kabul/ret aynı.
  Bağ: `glyph_position_lookup_cases` `frame_layout` ve `glyph_substitution_engine_stress` `layout` sizeof'u
  sabitle karşılaştırır, düzen değişince kırılır ve sabit elle güncellenir.

- **`data_ast/document` ve `data_ast/layout` C-ARITH 0 (A9, 2026-12-19):** `word_store` strict bölgeye
  girdi ve indisi `DocLine` (`< DOC_LINE_MAX`) aldı; `4k + 4` oda hesabı kanıtlı (en çok 2^30 - 4).
  `lines_put`, `d_line_set` de `DocLine` alıyor. `store_line_start` `DOC_LINE_LIMIT`
  ötesi satırda eskisi gibi `buf_resize(2^30)` ile süreci durduruyor, yalnız sözcük yazımı artık bu dalın
  içinde değil (zaten ulaşılmıyordu). `scan_add_edit_nls` `count_edit_nls`'in aynı aralıkta saydığı yeni
  satır sayısını (`left`) taşıyor ve sonuncuyu yerleştirince duruyor (aynı sözcükler, kalan baytları
  taramıyor); yazılan indisler `keep + added <= new_n <= DOC_LINE_MAX` ile sınırlı, `copy_tail_shifted`
  `ci + nl - c <= DOC_LINE_MAX` alıyor; `LINE_SCAN_MAX`/`LINE_COPY_MAX` kalktı. Tipte ulaşılamaz olan
  `event=word_store status=rejected reason=negative_index` satırı silindi. Layout: `slot_of` prelude
  `g1int_nmod2` yerine `arith_nmod`; `VISUAL_ROW_PENDING_WIDTH` makrosu `visual_rows.sats`'ta `~1`
  yerine `arith_neg(1)` (makro tanım dosyasının adlarıyla açıldığı için denetimli eksi kullanıyordu;
  `ui_workspace/visual/visual_wrap.dats`'taki yerel `ROW_PENDING_WIDTH` kopyası alan dışı, dokunulmadı).
  Ulaşılabilir her girdide davranış aynı.

- **Geniş tablolar tam hizalı (kullanıcı onaylı davranış değişikliği):** 64 sütunu aşan Markdown tablosunun
  65. ve sonraki sütunları artık kırpılmıyor: görsel izdüşüm (`visual_projection`) sütun genişliklerini sabit
  64'lük dizide değil, tablonun kendi sütun sayısına (en çok hücreli satır) göre ayrılan tipli dizide tutuyor
  (bellek tablo başına O(sütun)); her sütun en geniş hücresine dolgulanıyor, ayraç hücreleri çiziliyor. Sütun
  sınırı kalmadı: kullanılmayan `MAX_TABLE_COLS` (ast.sats) ve `TABLE_COLUMNS` kalktı. `size_limit_contracts`
  beklentisi 70 sütunun hepsini hizalı bekliyor (önceden 6'sı olduğu gibi çiziliyordu). Başka davranış aynı.
- **`checked_int.cats` silindi, `buf_append_at` teste taşındı (A9, 2026-12-19, kullanıcı onayı):**
  `_ATS_CCOMP_PRELUDE_USER_` artık doğrudan `airlock.cats`'i önyüklüyor (derleme anı `_Static_assert`'leri
  her birimde kalıyor); prelude'un `int`/`lint`/`llint` işlemleri artık `anth_checked_*`'e yönlenmiyor ve
  `airlock.cats`'teki `anth_int_fail`/`anth_checked_*` gövdeleri silindi. `src`'de C-ARITH 0 olduğundan
  uygulamada yönlenecek işlem kalmamıştı; `event=int_overflow status=failed` satırı artık hiçbir yerde
  basılamaz (testlerdeki kanıtsız aritmetik de artık düz C işlemi). `tcb.toml`'dan `checked_int_routing`
  kaydı silindi. C-ARITH ad listesi sabit (`c_arith.py`); `c_arith_rules` patsopt'un gerçek C'sinde düz
  `a + b`'yi yakaladığını sınıyor. `buf_append_at` uygulamada kullanılmıyordu: `mem.sats`/`mem.dats`'tan
  silindi, aynı günlük metniyle `tests/memory/buf_append_at_contracts.dats` içinde `buf_index_borrow` +
  `bufn_capacity` + `buf_append_range` üzerine yazıldı. Uygulamanın davranışı aynı.
- **`strlen_of` sonuç tipi (A9, 2026-12-19):** `os/cstr.sats`'ta `StrlenFit` kaydı, `strlen_fit` ve
  sığmayan dizede sessizce 0 veren `strlen_sz` kalktı; tek uzunluk yüzü `strlen_of` (makro, aynı
  `SZ_MAX` karşılaştırması) `StrlenResult = [n:nat | n <= SZ_MAX + 1] int(n)` döndürür: sığan
  uzunluk ya da sığmayan dize için `STRLEN_TOO_LONG` (`SZ_MAX + 1`, her boyutun bir ötesi; eksi değer
  ve denetimli aritmetik yok). Değer ancak `strlen_fits(n)` (`n <= SZ_MAX`) dalında boyut (`Sz`)
  olarak kullanılabilir, ret değeri uzunluk sanılamaz; çağıran `else` kolunda kendi ret yolunu yazar. Önce
  `datavtype StrlenResult = StrlenFits of Sz | StrlenTooLong of ()` denendi: kurucu kutulu olduğu için
  her çağrı bir yığın hücresi ayırıyordu ve `performance_budgets` boşta kare `heap_allocs max=1 limit=0`
  ile düştü; düz, indeksli tamsayı ayırmasız aynı iki durumu taşır. Genel bir monad yok. Uzunluğa değil
  yalnız boşluğa bakan çağıranlar (`igt(strlen_sz(x), 0)`, `ile/ieq(.., 0)`; 26 yer) uzunluk ölçmez:
  `cstr_is_empty` (`c_str_byte(s, 0) = 0`, yeni C güveni yok), bu yüzden sığmama sorusu onlarda doğmaz.
  Kalan çağıranlar iki kolu açıkça yazar (`strlen_of` src 41, tools 1, tests 52; önce
  `strlen_sz`/`strlen_fit` src 76, tools 1, tests 57); ortak `strlen_or(s, fallback)` yazılmadı (sessiz
  yutmanın adlı hâli olurdu). Ulaşılamaz kolun (2^30 baytlık C dizesi) yeni davranışı, çağıranın var
  olan ret yolu: belge/sekme ekleme ve sarma hiçbir şey yapmaz (`md_wrap` sekmeleri eşitlemeden olduğu
  gibi döner), genişlik 0, çizim yok (rozet hiç çizilmez), yol/belirteç/etiket eşleşmesi `false`,
  Markdown yolu değil, OpenType etiketi değil (`None_vt`), yerel varlık kökü `NativeAssetsRejected`
  (4000 bayt sınırı koluyla aynı) ve yol birleştirme `rejected()`, arama önbelleği `CacheSkip`/saklamaz,
  yazı tipi kaynak yolu boş, boşluk sorusunda sığmayan dize artık boş değil sayılır (eskiden boş).
  Testlerde sığmayan fikstür boş girdi olur ve beklentisi düşer, denetimler `false`/`test_miss` verir.
  Ulaşılabilir her girdide davranış ve günlük bit bit aynı; yeni günlük yok, kabuğa taşıma yok.
- **Satır kesme ilerleme toplamları doyurmalı (A10, 2026-12-20, onaylı taşma politikası):**
  `data_font/text` ve `text/span`'da ilerleme tablolarına yazılan üç toplam (`font_text_boundaries`
  kesim birleştirmesi, `font_span_runs_access` küme toplamı, `font_span_wrap_metrics` önek toplamı)
  `airlock_i32` ile int dışına çıkınca süreci durduruyordu; artık `saturating.hats` ile int ucunda
  durur (`(* clamp: *)`). Gerçek bir yazı tipi ve 2^30 baytlık metin bu uca ulaşmaz; aralık içinde
  sonuç aynı. Koşu ölçüsünün ilerlemesi (`font_run_measure`) ise kırpılmaz: kalemin en küçük ve en
  büyük değerleri 0'ı ve kalemi kapsadığı tipte taşınır, var olan sınır denetimi kalemin int olduğunu
  kanıtlar (`FontRunExtent` ilerlemeleri `I32`).

- A10 `data_ast` etkileri: `doc_selftest` yedi satırını (`gap=…`'den `fold_preserve=…`'ye) `DocSelftest`
  kaydı olarak döner, kabuk (`core_runtime/selftest.dats`, `doc_selftest_run`) aynı metin ve sırayla
  basar; `ast_fuzz` eksi adım reddi `AstFuzzStepsRejected` bulgusu, satırı kabuk basar (bulgu listesinde
  ilk sırada, eskiden basıldığı yerde). Tipte ulaşılamaz olduğu için silinen satırlar:
  `event=parse_status status=rejected reason=unknown|negative` (alan `ParseStatus`, `doc_parse_reject`'i
  yalnız `PARSE_` sabitleri çağırır) ve `event=wrap status=rejected reason=short_slice` (seçim
  `doc_text_range` ile, tipli aralık). Öz test çıktısı süre satırı dışında bit bit aynı.

- **`strlen_of` hata tipi (A10, 2026-12-20; kullanıcı kararı 2026-12-19 "Hata tipine çevir"):**
  `os/cstr.sats`'ta `StrlenResult` artık `datavtype StrlenFits of Sz | StrlenTooLong of ()`;
  `STRLEN_TOO_LONG` ve `strlen_fits` kalktı, uzunluk yalnız `StrlenFits` içinde yaşar. Her çağıran
  (`strlen_of` src 41, tools 1, tests 52; sayı değişmedi) `case+` ile iki kurucuyu `~` ile açar,
  `_` kolu yok, `StrlenTooLong` kolu var olan ret yoludur (davranış yukarıdaki maddedeki gibi).
  Kutusuz biçim değerlendirildi ve seçilmedi: ATS2'de yükü olan kurucu hep kutuludur; yalnız yüksüz
  kurucular (ayırmasız etiket) ile `@(etiket, int(n))` çifti uzunluğu kurucunun dışında, ret kolunda da
  kapsamda bırakır, yani önceki indeksli sayının adı değişmiş hâli olurdu. Bedel: her çağrı bir yığın
  hücresi ayırır ve `~` ile bırakır. Boşta karedeki tek çağrı (katlama oku `draw_s(">"/"v")`,
  `heap_allocs max=1 limit=0` ile düştü) bir baytlık uzunlukla doğrudan `font_draw` ile çiziliyor;
  rozet metni `badge_sized` içinde ölçülmüş `n` ile çiziliyor (ikinci ölçüm kalktı). Bütçe
  değişmedi: boşta `heap_allocs` 0, kaydırma p95 290, ilk kare 7.984, yazma 3.097, arama 2.819.
  Ulaşılabilir her girdide davranış ve günlük bit bit aynı.

- **`ui_workspace/visual`'ın kalan günlükleri iş raporu listesinde (A10, 2026-12-20; kullanıcı onayı
  "Evet, taşı", `9b8b85f3` kararının devamı):** `visual_wrap`'ın iki ve `visual_wrap_parallel`'in bir
  `line_outside_table` satırı (`ReportLineOutsideTable`), `wrap_start ... negative` satırı
  (`ReportWrapStartNegative`) ve `visual_projection`'ın `negative_position` satırları
  (`ReportNegativePosition`) `WorkReport` olur; metni `core_runtime/work_publish` aynen basar.
  - Günlükteki yerleri değişti: oluştukları anda değil, `font_work_publish` aktarma noktasında görünürler.
    Projeksiyonun `Font`'u yok: `visual_projection_make` notlarını sırayla döner, `fresh` onları
    `font_report` ile Font'a yazar. Gömülü seçimi kopyalama (`copy_projected`, Font'suz) ve testler
    notları hemen `work_reports_print` ile basar (orada yer değişmedi).
  - Tipte ulaşılamaz olduğu için silinen satırlar: düğüm konumları `DocPos` (doğal) olduğundan
    `what=mask_start|mask_end|pad_set|cell_start|shown_cps|pad_delim` ve ayraç satırı olan tablodaki
    `plain_first`/`delim_align`. Kalan tek ulaşılabilir durum ayraç satırı olmayan tablo (`delim = ~1`):
    `what=plain_first value=-1` ve `what=delim_align value=-1`.
- A10 `data_ast/layout` etkileri: `visual_paragraphs_make` ve `visual_plans_make`'in satır sayısı
  parametresi tipli (`{n:nat | n < VISUAL_LINE_COUNT_BOUND_S}`; çağıranlar `doc_nlines`, tipli
  `visual_shaped_make` ve sabitler verir). Tipte ulaşılamaz olduğu için silinen satır:
  `event=visual_paragraphs_make status=rejected reason=negative_count|beyond_lines value=…`.
  Kalanlar ulaşılabilir (düz `int` yüzleri, paylaşılan `Buf` sözcükleri) ve taşınmaları `data_ast/document`,
  `ui_workspace/visual` ve 30'dan çok çağrı yeri ister; `performance_note` iş sayaçları (`layout_builds`,
  `layout_updates`) yerleşimin `Font`'u olmadığı ve testler sayaçları doğrudan okuduğu için çekirdekte kalır.
- A10 `TextFileError` bir `IngressError` taşıyor (`data_text/source`): okuyucu (`os/fs_buf`) nedeni
  kendisi veriyor (boyut okunamadı/açılamadı → `IngressMissing`, sınır aşıldı → `IngressTooLarge`,
  kısa ya da başarısız okuma → `IngressIoFailed`; gömülü yüzde negatif boyut → `IngressOutOfRange`).
  `font_faces` ve `native_text_assets_load` içindeki IngressError → sayı eşlemesi kalktı. Okuyucunun
  int kodunu taşıyan hata kayıtları artık `cause = IngressError` taşıyor: `SfntError`, `MirrorError`,
  `BracketError`, `PropertyError`, `ScriptError`; okunamayan dosyada okuyucunun nedeni, denetimden
  geçmeyen veride `IngressMalformed` (betik doğrulama bütçesi aşımında `IngressTooLarge`).
  Normalleştirme tablosunun yükleme reddi ayrı bir kayıt: `NormalizationLoadError = @{reason, cause}`
  (`NormIo(cause)`, `NormTable(error)`); metin işleme hataları (`NormalizationError`) değişmedi. Kayıtlar
  düz kaldı (ayırma yok). Bu kodlar günlüğe yazılmıyordu; günlük metni ve sırası, test beklentileri
  aynı (sfnt_conformance artık `code != 0` yerine okuma hatasının `IngressMissing` olduğuna bakıyor).
  `ingress_read_file` dosya varken yalnız `IngressTooLarge`'ı aynen, gerisini `IngressIoFailed` olarak
  bildiriyor (eskiden `~2` → TooLarge). `face_size_acceptable` içindeki `FileRejected(e) => false`
  bir sorgunun dürüst yanıtı olarak kaldı. `[ignored_signals]`: `src/data_font/resources` 2 → 1,
  `src/data_font/native/text` 1 → 0 (satır silindi); yeni satır açılmadı. `text_file_free` içindeki
  `~TextFileError(e) => ()` kolu sayılmıyor: kullanıcı onaylı (2026-12-20) kural değişikliğiyle
  `ignored_signals`, adı `_free` ile biten yıkıcıların hata kolundaki `()` dönüşünü saymıyor (yıkıcı
  hatayı işlemez, yalnız belleği bırakır; `false`/`0`/`~1` dönen kollar sayılmaya devam ediyor).
- **Metin parçası şekillendirmenin günlükleri Font'un rapor listesinde (A10, 2026-12-20; `WorkReport`
  kalıbı, kullanıcı onaylı):** `data_font/text/span`'in dört günlüğü
  (`event=font_span_make status=rejected reason=base_direction_not_0_or_1`,
  `event=native_span_shaping reason_code=… detail=… source_start=… source_end=… script=…`,
  `event=native_span_coverage first_scalar=<değer>|none`) artık şekillendiren iş parçacığının `Font`'una
  `ReportSpanBaseDirection`, `ReportSpanShaping`, `ReportSpanCoverage`, `ReportSpanCoverageNone` olarak
  yazılır (`font_report`). Kabuk `font_work_publish`'te aynı metinle, oluştukları sırayla basar; günlükteki
  yerleri satır kırma raporlarındaki gibi aktarma noktasıdır. Aktarma çağırmayan testlerin raporları
  basılmaz, `font_free` siler. `shape_golden` her metni şekillendirdikten hemen sonra aktarır; altın çıktı
  aynı. Taban yön reddi tipte ulaşılabilirdi (`BidiLevel` 0..255); 2026-12-22'de taban
  sütunu tiplenince (aşağıdaki madde) `ReportSpanBaseDirection` ile birlikte silindi.
  Kalan sekiz çağrı `performance_note`/`performance_here`: şekillendirme sayısı, şekillendirilen bayt ve
  çağrı içindeki yığın ayırma farkı. Fark yalnız çağrının içinden ölçülebilir; bayt toplamı `font_count`'un
  tek artırımına sığmaz (miktarlı sayım `data_font/resources/font.sats`'ta yeni yüz ister), bu yüzden
  kaldılar: `pure_effect_calls` span 12 → 8. `layout_golden` de satır kırmadan sonra aktarır. Aynı
  şekillendirme çağrısında başka modülün günlüğü (ör. `gsub_multiple`) anında basıldığından span
  satırlarının önüne geçebilir: `verify.sh` referans izleri kullanıcı kararıyla (2026-12-20,
  "Referansları yenile") yenilendi; layout kümesinde 175 dosyada yalnız satır sırası değişti, satırlar
  çok-küme olarak aynı (öbür kümeler değişmedi). İz araçları (`shape_diff`, `math_diff`) da çizimden ya
  da şekillendirmeden hemen sonra `font_work_publish` çağırıyor.

- İşçi iş parçacığının başlangıç argümanı (kullanıcı kararı 2026-12-21, "Hemen bitsin"): `worker_main`
  argümanı `maybe_below(_, POOL_MAX)` ile bir kez denetler; `[0, POOL_MAX)` dışındaysa iş parçacığı hiçbir
  kilide, halkaya, sayaca dokunmadan hemen `the_null_ptr` döndürür. Eskiden `clamp_wid` geçersiz değeri 0'a
  kırpıyor, iş parçacığı 0 numaralı işçi gibi çalışıyordu. Geçerli kolda davranış aynı; `clamp_wid` silindi.

- Satır yazı boyutu (`RowStyle.px`, `VisualRow.px`): yazı tipinin eski boyutunu geri yükleyen dört çağrı
  (`visual_query` iki, `visual_paint`, `visual_wrap`) artık `font_get_px`'in tipli değerini
  `font_set_px_of` ile veriyor. Satırın kendi boyutu düz `int` kalıyor: satır kayıtları
  (`visual_rows_storage.dats` `row_read_at`, 5. kelime) ve işçi iş kayıtları (`visual_wrap_parallel.dats`
  `record_segment`, `WRAP_JOB_PX`) 32 bitlik tamponlardan okunuyor; sınırı tipte taşımak tamponlar yerine
  tipli dizi ister, bu da satır tablosunun blok kopyalarını (`visual_wrap.dats` `bufn_copy`/
  `buf_append_range`) ve iş parçacıkları arası kayıtları değiştirir. Okumaya kapı koymak aklama olacağından
  `font_set_px_val` ve iki ret günlüğü yerinde kaldı.
- **Belge yükleme sonucu veri olarak (2026-12-21):** `doc_load_read` artık günlük basmıyor ve sayaç
  saymıyor; sonucu `DocLoad` (`DocLoaded`, `DocLoadMissing`, `DocLoadRejected of IngressError`) olarak
  döndürüyor, `doc_load_note` yalnız metni kuruyor. Günlüğü çağıran, yüklemenin hemen ardından
  `doc_load_log` (eski metinler: `DOC load_ok`/`load_failed`, geçersiz UTF-8 için önce
  `event=doc_read status=rejected reason=bad_utf8 ...`; her yükleme bir `PERF_DOCUMENT_LOADS`) ya da
  `doc_loaded_log` ile basıyor; metin ve sıra aynı. `doc_load_read_checked` kalktı: sekme yolunda kabuk
  (`tab_effects.hats` `app_tabs_open_note`) yükler, günlüğü basar, reddedilen notu `doc_load` olarak
  raporlar ve belgeyi `tabs_open_loaded`'a verir (eski `tabs_open_note`); yok sayılan hata kolları
  (`NoteRejected(_) => true`, `IngressIoFailed() => false`) açık kollara döndü. Günlük yazıcısı belge
  modülünde kaldı: gömülü notlar çizim sırasında saf çekirdekte (`embed_document_cache.hats`) yükleniyor
  ve testler (`visual_layout_cases`, `embed_scheduler_cases`) `PERF_DOCUMENT_LOADS`'u aktarma çağırmadan
  hemen okuyor; sayımı `WorkReport` ile kare sonuna ertelemek test beklentisini değiştirirdi
  (`pure_effect_calls` 25 → 23, `ignored_signals` 2 → 0).
- **Şekillendirme sayıları Font üzerinde (2026-12-21):** `src/data_font/text/span`'da okunan bayt ve
  yığın ayırma sayıları veri olarak birikiyor; `WorkTally`'ye `shaped_bytes` ve `shape_heap_allocs`
  alanları, miktarlı `WorkAmount` (`AmountShapedBytes`, `AmountShapeHeapAllocs`), `work_tally_add` ve
  `font_count_amount` eklendi (0 ya da eksi miktar, `performance_note` gibi, bir şey eklemiyor); kabuk `work_publish` ile
  `PERF_SHAPED_BYTES` ve `PERF_SHAPE_HEAP_ALLOCS`'a aynı miktarlarla aktarıyor. İki giriş işlevinin ortak
  başı `shape_begin` oldu. `PERF_SHAPE_CALLS` modülde kaldı: `visual_layout_cases` onu aktarmadan önce
  okuyor; `performance_here(PERF_HEAP_ALLOCS)` okumaları da kaldı: ayırma farkı tam şekillendirmenin
  başında ve sonunda iş parçacığının canlı sayacından okunmalı (`pure_effect_calls` 8 → 3).
- **Şekillendirme çağrı sayısı Font üzerinde (2026-12-21):** `shape_begin`'deki
  `performance_note(PERF_SHAPE_CALLS, 1)` yerine `font_count(f, CountShapeCalls())`; `WorkTally`'ye
  `shape_calls` alanı eklendi, kabuk `work_publish` ile `PERF_SHAPE_CALLS`'a aktarıyor. Sayacı okuyan
  `visual_layout_cases` (`wrap_scale`, `owned_row_plans`) okumadan hemen önce yalnız sayıları aktarıyor
  (`work_publish(font_tally_take(f))`; raporlar eski yerinde basılıyor); beklenen değerler ve çıktı
  metni aynı (`pure_effect_calls` `src/data_font/text/span` 3 → 2).
- **OpenType düzen günlükleri (2026-12-21):** test dışında çağrılmayan `ot_language_named_of` ve
  tek kullanıcısı `ot_record_list_at` testlere (`ot_layout_holder.hats`) taşındı; kısa dil listesi
  günlüğü testte aynı metinle basılıyor. Arama doğrulaması (`ot_lookups_work_n`) arama listesini ve
  sayısını indeksli alıyor, sonucu `OtLookupsWork(l, c)` (`LookupsWorkDone` yalnız `2 + 2 * c <= l`
  iken, `LookupsWorkRejected of OtError`); ayrıştırılmış tablo `OtLayoutTableInfoOf` taşıyor (aynı
  alanlar, liste sayısı kadar ofset sözcüğü tutuyor). Denetim sırası ve hatalar aynı; ret yolunda
  `Some_vt` yerine bir `LookupsWorkRejected` hücresi daha ayrılıyor (yalnız bozuk yazı tipinde, bir
  kez). `ot_lookup_span_of` `i < lc` alıyor ve tipte ulaşılamaz
  `event=ot_lookup status=rejected reason=lookup_list_outside_image` satırı kalktı. Kalan yedi
  günlük (kayıt satırı, dil sistemi, özellik, varsayılan script, alt tablo ofseti, kayıt araması)
  yükleme ve şekillendirme anında yeniden okunan, tipte taşınmayan çocuk aralıklarında; veri olarak
  taşınmaları saf ara modüllerden (shape, *_lookup, *_graph, native/shape) Font'a kadar yeni bir
  kanal ister (`pure_effect_calls` `src/data_font/opentype/layout` 9 → 7).
- **OpenType betik listesi aramaları (2026-12-21):** betik doğrulaması (`ot_scripts_work_n`) betik
  listesini indeksli alıyor, sonucu `OtScriptsWork(l, h, c)` (`ScriptsWorkDone` yalnız
  `h + 6 * c <= l` iken, `ScriptsWorkRejected of OtError`); `OtLayoutInfoAt` betik listesinin
  indekslerini taşıyor ve ayrıştırılmış tablo (`OtLayoutTableInfoOf`) satırların liste içinde olduğunu
  da tutuyor. `ot_script_select_of` `OtRecordFitOf(m)` alıyor ve kanıtlı ikili aramayla
  (`ot_record_find_n`) arıyor; tipte ulaşılamaz
  `event=ot_record_find status=rejected reason=list_outside_image` satırı src'den kalktı, src'de
  çağıranı kalmayan `ot_record_find_in` testlere (`ot_layout_holder.hats`) taşındı ve günlüğü orada
  aynı metinle basılıyor (tutucunun `ot_script_select`'i sığmayan listede iki arama günlüğü ve eksik
  çocuk veriyor, eskisi gibi). Denetim sırası ve hatalar aynı; ret yolunda `Some_vt`'ye ek bir
  `ScriptsWorkRejected` hücresi (yalnız bozuk yazı tipinde, bir kez); kabul yolunda ayırma yok (`pure_effect_calls`
  `src/data_font/opentype/layout` 7 → 6).

- **Yerleşim iş sayaçları (2026-12-21):** `layout_builds` ve `layout_updates` artık çağıranın
  `Font`'u üzerinde birikiyor (`WorkTally`'ye `layout_builds`/`layout_updates`, `WorkCount`'a
  `CountLayoutBuilds`/`CountLayoutUpdates`); kabuk `work_publish` ile aynı miktarlarla aktarıyor.
  Motor yaptığı işi `LaidOut.work` (`LayoutKept`, `LayoutBuilt`, `LayoutUpdated`,
  `LayoutUpdatedThenBuilt`, yerinde güncelleme tam yerleşime düştüğünde ikisi de sayılır) olarak
  döndürüyor; `doc_layout_mode` ve `doc_layout_clocked` `f: !Font` alıp sayıyı onun üzerine yazıyor.
  Testler zaten okumadan önce `font_work_publish` çağırıyordu; `edit_wrap_contracts` okumadan önce
  yalnız sayıları aktarıyor (`work_publish(font_tally_take(f))`, raporlar eskisi gibi Font'ta kalıyor).
  Yalnız öz denetimlerin (`--selftest`) ve `--fold-dump`'ın kullandığı `doc_layout` (Font'suz) işini
  hiçbir yere saymıyor: bu yollar sayaçları okumaz, fark yalnız `ANTHRACITE_PERF_LOG` ile çıkışta
  yazılan toplamda görünür. `doc_layout` zamanlaması (`performance_mark` / `PERF_PHASE_DOC_LAYOUT`)
  modülde kaldı: çağıranlar (`ui_workspace/visual`, `ui_workspace/render`) da saf çekirdekte ve kabuk
  aynı aralığı saramıyor. Kabul yolunda ayırma yok (`LayoutWork` yalnız sıfır argümanlı kurucular)
  (`pure_effect_calls` `src/data_ast/layout` 17 → 14).
- **Evre süreleri ve hata ayıklama sondası (kullanıcı kararı 2026-12-21).** Karar: "kabukta ölç,
  anlam kaysın; çekirdekte yalnız debug modda, yalnız önişlemci bayrağıyla etkin bir ölçüm olabilir,
  release'de asla devreye girmez". Saf çekirdekteki beş evrenin (`visual_paint`, `visual_prepare`,
  `doc_layout`, `font_glyph`, `ast_reparse`) kabukta ayrı bir karşılığı yok: dördü aynı
  `draw_focus_pane` çekirdek çağrısının içinde (kabukta `DRAW_PANES` onu zaten sarıyor), yazma yolu
  `ui_workspace/tabs` üzerinden `doc_insert` → `ast_reparse_v2`'ye iniyor (kabukta `EVENT_DISPATCH`).
  Bu yüzden release'de bu evreler ölçülmüyor (`calls=0`); anlamları var olan kabuk evrelerine
  (`frame_total`, `event_dispatch`, `app_draw`, `draw_panes`) kaydı. CMake
  `-DANTHRACITE_PHASE_PROBE=ON` (varsayılan kapalı, Release'de yapılandırma hatası; `check-perf` ve
  `verify.sh` açmaz) patsopt'a `-DATS ANTHRACITE_PHASE_PROBE` geçiriyor; çekirdekteki
  `#ifdef ANTHRACITE_PHASE_PROBE` blokları eski alt aralıkları aynı `PERF_PHASE` yuvalarına yazıyor
  (kabuk bu yuvalara yazmaz). Bayrak kapalıyken patsopt blokları tip denetiminden önce düşürüyor:
  üretilen C'de iz yok. `visual_paint` dört sarmal yerine ortak `paint_rule`'da bir kez ölçülüyor
  (`doc_visual_take`/`put` aralık dışında, satırsız belgede kayıt yok). ATS024 yalnız bu bayrağın
  `#else`'siz bloğundaki `performance_mark` / `performance_mark_end` çağrılarını saymıyor.
  `ensure_index_step.hats` (kabuk) ve `core_render` (etki sahibi) ölçümleri yerinde.
  `ab_compare.py` release'de `first_frame_cpu` ve `rend_flush`'ı, probe derlemesinde beş evreyi de
  karşılaştırıyor (`pure_effect_calls` `src/ui_workspace/visual` 16 → 0, `src/data_ast/layout`
  14 → 12, `src/data_ast/parser/block` 8 → 6, `src/data_font/atlas` 2 → 0).

- **Glif çizimi FreeType'ın ipucusuz gri yoluyla piksel piksel aynı (kullanıcı kararı 2026-12-21).**
  Karar: "sektör standardı ile aynı çizimi yapalım, bizim tek farkımız ATS2 ile matematiksel ispat
  olsun, kod piksel piksel aynı çıksın; sektör standardında matematiksel bir saçmalık varsa orada
  yolları ayırırız". Hedef FreeType 2.14.3'ün `FT_LOAD_NO_HINTING` + `FT_RENDER_MODE_NORMAL`
  çıktısı: yükleyici noktaları 26.6'da `FT_MulFix(u, FT_DivFix(64 px, birim/em))` ile bırakıyor
  (bileşikler aşağıdan yukarı, hayalet noktalar ve -pp1 kayması FreeType'ınki), tarayıcı `ftgrays.c`
  (`font_gray`, `font_decompose`, `font_fixed`), kutu `ft_glyphslot_preset_bitmap`'inki. ≤ 18 px
  alfa artırması kalktı. Sentetik kalın `FT_GlyphSlot_Embolden` (güç `px * 0x0AAA / 1024`, 26.6;
  `FT_Outline_Get_Orientation`, `FT_Vector_NormLen`, `FT_Outline_EmboldenXY`), ilerleme `pp2.x -
  pp1.x` (kalında `+ xstr`), piksel ilerleme `FT_PIX_ROUND / 64`. Bilinçli iki sapma: dolgu kuralı
  `|alan| >> 9` ve hücre alanının `llint` birikimi; etkileri `ft_parity_golden`'da ölçülü: beş yüz
  (Plex Mono Regular, SemiBold, Light, LightItalic, Noto Naskh Arabic), dokuz boy ve dört kalın boy,
  65 bölüm, kutu, kapsama ve 26.6 ilerleme FreeType'ın kendisinin yazdığı golden'la
  (`tools/font/ft_parity_golden.py`, `golden-update` yazmaz) 0 fark. Kanıtlanamayan doğrusal olmayan
  sınırlar `(* clamp: *)` notlu çalışma zamanı kelepçeleri: anahat noktası ±512 px, kutu kenarı 254,
  hücre cover ±2^30 ve alan ±2^61, DDA toplamları ±2^61, kübik iş sınırı 2^17 (aşılırsa anahat
  reddi), NormLen önnormalize bileşeni 2^17, Newton'da b'nin 2^18'i aşması, ilerleme 0 .. 2^30 -
  1024; hiçbirine gömülü yüzlerde ulaşılmıyor. Beklenti değişiklikleri: `glyph_bold_contracts`
  (kalın kütle merkezi sağa, tam piksel en az 240, ilerleme normal ya da bir piksel fazlası; üçü de
  FreeType'ın kendi davranışı), `face_raster_golden` ve `outline_golden` (DejaVu'da pp1 ≠ 0 olan 58
  glif). Kapsam dışı: CFF paritesi (CFF yolu aynı `MulFix`'i kullanıyor ama FreeType'ın CFF
  yükleyicisiyle karşılaştırılmadı), eksen dışı ölçekli bileşen ofsetinde `FT_Hypot` (CORDIC) ve
  OVERLAP_SIMPLE/COMPOUND bayrakları.

- **Çift yönlü metin belgesinin sütunları tipli (kullanıcı kararı 2026-12-22: "tipler daha da sıkı
  olsun").** `BidiDocumentOf(n)`'de taban yön sütunu `BidiBaseByte` dizisi (değeri tipte 0 ya da 1 olan
  tek bayt, `char(l)`), paragraf sonu sütunu `ParagraphEnd(n)` dizisi (`e <= n`); seviye sütunu bayt
  tamponu olarak kaldı, çünkü bir bayt tam olarak bir `BidiLevel`'dir. `bidi_document_store_at` seviyeyi
  ve tabanı tipiyle, sonu `i < e <= n` kanıtıyla alıyor. Sonuç: `bidi_document_paragraph_end_at`'in
  çalışma zamanı denetimi ve `event=int_range` günlüğü, `font_span_build`'in "0 ya da 1 değil" kolu ve
  `ReportSpanBaseDirection` ulaşılamaz olup silindi. Sütun bellekleri aynı (n, n ve 4n bayt); boş metinde
  taban ve son sütunları artık birer bayt değil 0 bayt sayılıyor.

- **Düz `int` bildirimleri sayılıyor (kullanıcı kararı 2026-12-22, ATS039 `plain_int_decls`).** Karar:
  dışarıyla konuşan yerler sonuç türüyle sarılır ve hata tipi döner; geri kalan her yer katı tipli ve
  kanıtlıdır. Eski sayaçlar düz `int` parametreyi ve alanı görmüyordu. Satır yalnız gerçek olguyla iner:
  indeks (`int(n)`), aralık türü ya da `datatype`. `I32` düz `int` gibi sayılır, çünkü her `int`'in zaten
  bildiği şeyi söyler.

- **Dışa yazan işlemler hata tipi dönüyor (kullanıcı kararı 2026-12-22).** Karar: "dışarıyla etkileşimde olan
  güvenilmez yerleri sarıyoruz ve hata tipi dönüyoruz".
  - Yazma, yeniden adlandırma, silme ve klasör açma `Effected` döner (`EffectDone` | `EffectFailed of IngressError`,
    `effect/need.sats`). Değer doğrusaldır: çağıran, hatayı görmeden geçemez. Başarı kutusuzdur; hata bir hücredir.
  - `errno` yalnız klasör açma ve okumada okunur (BUG-053, BUG-058); öbür çağrıların nedeni yalnız `IngressIoFailed`'dir, daha ince bir neden uydurulmaz.
  - C'nin ham `int` yanıtı yalnız `os/fs_buf.dats` içinde, bir kez ayrıştırılır (`count_or_none`, `zero_is_done`,
    `sub_second`); `src`'nin öbür dosyaları `os/fs.sats`'ın `int` dönen bağlarını çağırmaz.
  - Yapılandırma okuması yokluğun nedenini taşır (`ConfigLack`: klasör yok, dosya yok, boş, reddedildi); etkin kasa
    `ActiveVault`, oturum yazımı `SessionView`.
  - Yüz yükleme `FaceLoad`, metin motorunun başlangıcı yüksüz `EngineStart`.
  - X11 olayının ham alanları çözücünün girişinde bir kez okunur (`TextCount(m)`, `PxRead`, `ButtonRead`, `KeyCharRead`).
  - Davranış, günlük metinleri ve sıraları aynıdır.

- **OpenType ve glif koşusu tipli (kullanıcı kararı 2026-12-22, K4).**
  - Yüzün glif sayısı `OtGlyphCount`'tur (1..65535). Yalnız kapılarda (`ot_glyph_domain_of`) ayrıştırılır, tablo
    okuyucuları yeniden denetlemez. Dosyadan okunan glif kimliği `natLte(65535)`'tir; `g < glyphs` taşınmaz, çünkü her
    sözcük için yeni bir denetim isterdi.
  - Tablo sözcükleri `natLte(65535)`. Bağlam eşleşmesinin girdi boyu pencereye kanıtla bağlıdır (`s + w <= k`).
  - Glif düğümü `GlyphLinkId`'dir (düğüm ya da ~1). Bayt sütunundaki ham sözcük tek kapıdan, `glyph_storage_node`'dan
    geçer; bulunduysa sözcüğün kendisi `n`'nin altındadır.
  - Konumlandırma ölçeği `glyph_position_initialize_bytes`'ta bir kez ayrıştırılır (birim 16..16384, punto 1..65535);
    glif başına aralık denetimi yoktur.
  - `GlyphPosition` koordinatları bilerek düz kalır: 32 bit toplamlardır, aralık vermek kırpma isterdi.

- **Başarısız kayıt hiçbir şeyi silmez, okunamayan ayar dosyası ezilmez (kullanıcı kararı 2026-12-22, davranış
  değişikliği).**
  - Notun kaydı başarısız olursa kaydedilmemiş kopyası ve düzenleme tabanı kalır; ikisini yalnız yazılan kayıt siler.
  - Var olan ama okunamayan `config.json` (yetkisiz, 10 MB üstü) hiçbir kayıtta değiştirilmez. Denetim tek yazıcıda,
    `config_save_prefs`'tedir; atlanan kayıt günlüğe yazılır (`kind=config.prefs fallback=prefs_not_saved`). O oturumda
    değiştirilen ayarlar kaydedilmez.

- **Belge ağacı tipli (kullanıcı kararı 2026-12-22, K2).**
  - Düğüm tablosu `NodeRec(n)` dizisidir: kaydın metin aralıkları belgenin boyuna bağlıdır. Tablo ayrıştırma boyunca
    yalnız büyür (`n0 <= n1`); bu yüzden eski bir düğüm numarası yeniden denetlenmez.
  - Artımlı ayrıştırmanın düğüm eşlemesi eski tabloda ikili aramadır; başlangıçların artan sırada olmasına dayanır
    (`ast_verify`'ın ilk kuralı).
  - Katlama bölgesi `owner + 1 < fend <= SZ_MAX` taşır; tablo `FoldTableOf(n)`'dir. Bağlantı hedefleri dizini
    `AnchorsUnbuilt | AnchorsBuilt`'tir.

- **Çizim ve yazı tipi tipli (kullanıcı kararı 2026-12-22, K5).**
  - Çizim yeri `DrawPlace`'tir (±126 · PX_MAX; K14 öncesi 120): pencere yüksekliği ve bir boy daha eklenince taşmaz, bu yüzden
    kırpmanın 64 bitlik kelepçesi silindi. Yürürlükteki kırpma `RenderClipBox`'tır (pencerenin içinde, boyu 0 ya da
    fazla); yığın ham tampon değil tipli dizidir.
  - Glif kutusunun atlasın içinde olduğu `gmet`'in tipindedir (`GLYPH_BOX`); önbellek satırı `GlyphCacheRow`'dur.
    Çizen ve toplayan yerler kutuyu yeniden denetlemez.
  - Yazı boyu `FontPx`, yüz kimliği `FaceId` (`FaceIdRead` henüz önbelleği olmayan yüz için ~1 de olabilir), gömme
    seviyesi `BidiLevel`, anahat noktası `OutlineCoord`, kontur sonu `ContourEnd`, dosya sözcükleri `SfntU16`/`SfntU32`.
  - CFF'nin 16.16 sayısı `Cff16`'dır: aralığı yoktur, çünkü 32 bitlik her sözcük geçerli bir 16.16 sayısıdır. Kaydın işi
    onu font birimi ve pikselden ayırmaktır; toplama doyan aritmetikle yapılır, font birimine tek yerden (`fx_round`)
    ve aralıklı tiple çıkılır.

- **Metin tabloları, resim ve arama tipli (kullanıcı kararı 2026-12-22, K3).**
  - Karakterin tek tipi `UnicodeScalar`'dır (0..0x10FFFF). UTF-8 çözücü onu baytlardan kanıtlar (ilk bayt ikinciyi
    sınırlar), tablo dosyaları yüklenirken bir kez ayrıştırılır; sonrasında hiçbir okuma yeniden denetlemez. Vekil
    kod noktalarını tip dışlamaz, tabloların kapıları değerle reddeder.
  - Metin, betik, ayna, ayraç ve normalleştirme sütunları ham sözcük tamponu değil tipli dizilerdir. Sınıf kodu
    `PropertyValue(kind)`'dır: kodu okuyan, tablonun tutamayacağı bir değer için dal taşımaz.
  - JPEG taraması `JpgCoding` ve `JpgData` ile tiplidir; bileşen kümesi 0..15'tir. Çözücülerin yalnız testlerin
    kullandığı boy yüzleri `tests/support/test_decoded.hats`'tadır.
  - Arama dizini `IxFileRow` dizisidir; satır deposu `SearchStoreOf(r)`, eşleşme satır aralığı birleştirmede bir kez
    denetlenir.
  - Uçtaki davranış değişti (gerçek bir kasa ulaşmaz): 2^28 - 1 karakterden uzun metin süreci durdurmak yerine
    reddedilir; dizin 2^26 - 1 işarette, bir işçinin sonucu 2^25 satırda kesilir; sırası bozuk bir eşleşme aralığı o
    dosyanın satırlarını bitirir.

- **Sekme, menü ve araç takımı tipli (kullanıcı kararı 2026-12-22, K7).**
  - Sekme, düğüm ve imleç numarası `TabIx`'tir (~1 ya da doğal sayı). Düz int'i tek kapı `tab_ix` ayrıştırır ve bunu
    çağıran yapar; sekme modülünün içi yeniden denetlemez.
  - Menü satırı kendi menüsünün satır sayısına bağlıdır (`MenuVariantOf(n)`, `MenuRowHit(n)`): olmayan satır için dal
    yoktur. Simge `UiIcon`'dur; başparmağın boyu izine bağlıdır (`ThumbLen(h)`).
  - Ağaç satırının derinliği tek kapıdan (`depth_read`) geçer; `meta_depth` ayırma yapmadan `DepthRead` döner.
  - `state`'in olayları düz kaldı: sınaması yüklere INT_MIN ve INT_MAX verir.

- **Pencere, çekirdek ve ağaç silme tipli (kullanıcı kararı 2026-12-22, K6).**
  - Olay beklemek ve bekleyen olayı saymak `Ingress` yetkisi ister (`ingress_wait`, `ingress_pending`); ham `plat_wait`
    ve `plat_pending` yalnız `src/ingress`'in içe alabildiği `x11_events.sats`'tadır.
  - İşçi halkasından okunan iş türü, yuva kazanılınca bir kez `WorkerKind` olur; atomik işlemler ve sıraları aynıdır.
  - Klasör silme ATS2'dedir ve `Effected` döner: sonuç kökün kendi silinmesidir, içeride kalan her şey kökü de tutar.
    Başarısızlık günlüğe yazılır (eskiden hep başarı dönüyordu). İçerideki sembolik bağ izlenmez, kendisi silinir.
    C gövdesini yalnız öz sınamanın geçici klasör temizliği kullanır.

- **Yazı tipi yüzleri ve tabloları tipli (kullanıcı kararı 2026-12-22, K9).**
  - Bir yüzün neden alınmadığı `FaceVerdict`'tir (okunamadı, boyu uygun değil, yazı tipi değil, stil yüzü uyuşmuyor);
    başarısız `FaceLoad` bu kaydı taşır. Yüz kimliği `FaceId`'nin kendi yaprağı vardır (`resources/face_id.sats`).
  - Glif sayısı tek yerde, `native_shape_cache_parse`'ta `OtGlyphCount` olur. `OtSpan`'ın iki alanı doğal sayıdır.
  - GPOS satır numarası 64 bitte tam hesaplanır ve önbelleğin satır sayısıyla bir kez karşılaştırılır (`gpos_row.hats`).
  - Metin uzunluğu `Nat`'tır; düz int yalnız `font_draw_at`'in dilim uzunluğudur, tek kapıda ayrıştırılır (K14).
  - 26.6 kalem koordinatları (`FontRunPen`, `FontRunExtent`) ve `Cff16` bilerek düz kaldı: 32 bitin tamamı geçerlidir.

- **Yerleşim ve görsel satırlar tipli (kullanıcı kararı 2026-12-22, K8).**
  - Satır numarası `DocLine`, satır sayısı ya da sonrası `DocLineCount`, görsel satır `RowIndex`'tir. Aralığını söylemeyen
    satır numarası kalmadı (K15, `doc_line_ix` silindi); tablo dışı bir satırın geometrisi 0 okunur.
  - Okuma görünümü `Toggle`'dır; kirli satırlar (`DirtyLines`) ve ham satırlar (`RawFirst`, `RawLast`) sıralı ya da boştur.
  - Yerleşim önbelleğini düşürmenin kendi yüzü vardır (`doc_layout_cache_drop`); sahte sürümle saklama kalktı.
  - Sarma işçisinin sonucu yalnız `add_record`'da ayrıştırılır; reddin nedenleri ve sırası eskisi gibidir.

- **Uygulamanın çizim tarafı tipli (kullanıcı kararı 2026-12-22, K12).**
  - Bölme `PaneIx` (0 ya da 1), şeridin gösterdiği bölme `PaneFilter` (`~1`: hepsi), gezinme yönü `NavWay`, birleştirme
    penceresinin sütunu `MergePlace`'tir. Saklanan bölme baytı `pane_ix`'te okunur.
  - Üst veri tablosunun satırı `MetaRow`'dur: tablonun sonu yalnız okunduğu yerde (`meta_words`) sınanır, `~1` bulunamadı
    demektir.
  - Tablodan okunan ham sözcükler (`MetaWords`, `TreeRow`, `SearchRow`) düz kaldı: aralık kapısı kare başına dal eklerdi.

- **Uygulamanın olay ve durum tarafı tipli (2026-12-22, K11).**
  - Arama kapsamı (`SearchScope`) ve durumu (`SearchState`) yüksüz datatype'tır; düğme numarasını kapsama tek kapı
    `search_scope_of_button` çevirir. Ağaç satırı `TreeSource`, dikdörtgen sınaması `Place`, bölme `PaneIx`'tir.
  - Sıçrama sözcükleri tablodan tek yerde okunur (`hit_place_in`); olmayan ya da eksi satır dosyanın başıdır.
  - Editör durum makinesi yük taşımaz: seçimin ve ayırıcının ölçüsü sahibindedir.
- **`render` tipli (2026-12-22, K10).** Kabuk isteğinin türü (`MemoKindOf`), formül komutu (`MCmdOf`) ve formülün
  gösterimi kapalı türdür. Örtülen düğüm `NodeIx(n)` döner, yeniden sınanmaz. İşaretçinin y'si `PointY`, işçi `WorkerIx`'tir.
- **Ortak modüller (2026-12-22, K13).**
  - `mem_array_*` sayısı `n <= SZ_MAX` ister. Kendi sınırı olmayan büyütme `mem_array_admit` ile sorulur.
  - `foundation/int_kinds.sats` kalktı: işaretli değer kendi modülünün aralık tipini ya da `I32` döner.
  - Not yükleme günlüğü `core_runtime/document_log`'dadır, çekirdek `DocLoad` döndürür.
  - `dir_next_entry` en az 256 bayt yer ister, ad hiç kesilmez. Klasör kopyası sınırı aşarsa `EffectFailed` döner.
  - Adım sayısı veriyle büyüyen karşılıklı özyineleme `fnx` ile yazılır: yığının büyümemesi C derleyicisinin kuyruk çağrısı
    iyileştirmesine bırakılmaz (klasör kopyası ve silmesi).
- **Çizim ve yazı yüzleri tipli (2026-12-22, K14).**
  - Dikdörtgenin yeri `DrawPlace`, boyu `WindowY`'dir. Üst kenarı `RectTop`'tur: belge kutusunun alt kenarı bir pencere
    uzaklığı ile bir görünüm boyunun toplamına varabilir. Boyanan genişlik `RowPixels`'tir.
  - Satırın paragraftaki yeri `ParagraphOffset`'tir; sıra ve sınır yalnız `native_text_analysis_window`'da sınanır.
  - Bilerek düz kalanlar: `loc_*` (GL'in ham yanıtı), `glyph/position` koordinatları ve kalem kayıtları (32 bitin tamamı
    geçerli), kendi tampon sütunlarımızın ham sözcükleri (`glyph_components_of`, `merge.total`, `word`).
- **Belge yüzleri ve arayüz artıkları tipli (2026-12-22, K15).**
  - Bir kapının sonucu okuduğu değere indekslenir (`IxRead(n,i)`): indeksi zaten kanıtlı olan çağıran kapıdan geçmez.
  - Metnin sonuna kendisi kırpan belge işlemleri `Nat` alır (`doc_set_caret_*`, `doc_delete_range`, `doc_select_word_at`);
    `doc_line_of` ve `doc_reveal` `DocPos` alır.
  - Tablo satırının sözcükleri tek kapıda ayrıştırılır (`TreeRow`, `PathRow`, `SearchRow`); bozuk satır "satır yok"tur.
  - Birleştirme penceresinin yerleri parça sayısına indeksli `ChunkPlace` dizisidir, pencere açılırken bir kez ayrılır.
- **İşçi çekirdeği, arama ve dış kapılar tipli (2026-12-22, K16).**
  - C'den çağrılan sayaç yüzleri ayrı `_flat` adlarıyla durur ve `counter_ix`'ten geçer; ATS içi yüzler tiplidir.
  - Çekirdek yazmaçları değer sınıfına göre ayrılır (satır, sayım, parça, yapı numarası). `c_cells_hold_their_writes`
    varsayımı yeni hücreye genişletilmedi: yuvanın iş türü ve parçanın ilk dosyası okunduğu yerde ayrıştırılır.
  - Kataloğun kesildiğini `IxCover` söyler. İzleyici tablosu sözcük tamponu değil, tipli dizidir (`WatchTable`).
  - `LockUnavailable` nedenini (`IngressError`) taşır. Açılamayan ayar klasörü ve alınamayan kilit günlüğe yazılır.
  - `tab_ix` kapısı kalktı: sekme numarası, yapı numarası ve satır kaynağında tiplidir.
- **Karşılaştırmalar indeksli, bayt tipli (2026-12-22, K17).**
  - `src`'de sayılar `= <> < <= > >=` ile karşılaştırılır; düz `int` alan `ieq`, `ine`, `ilt`, `ile`, `igt`, `ige` kalktı.
    Testlerin düz sayıları için aynı adlar `tests/support/test_compare.hats`'tadır. Tipin kanıtladığı aralık sınamaları silindi.
  - Tampona yazılan ve aranan bayt `ByteValue`'dur. C dizesinin baytı `cstr_byte`, eşitliği `cstr_same` ile okunur.
  - Bayrak `anth_bit` ile sınanır, bayrak ve maske doğal sayıdır. Eksi olabilen sözcük ve X maskesi işaretsiz sözcükte sınanır;
    `anth_iand` kalktı.
  - Kanıtsız iki yazma alt baytı adıyla tutar (`pad_byte`, `bidi_raise_level_at`): sınır sütunun içeriğindedir, tipinde değil.
  - Bilerek düz kalanlar: `arith_unproven_*`, `saturating.hats`, ham 32 bitlik sözcükler (`bufn_get32`, `bufn_set32`), `seen_int`.
- **Son dilim: GL konumu, kabuk yüzleri, muafiyetler (2026-12-22, K18).**
  - C'den gelen anlamlı bir tanıtıcı `abst@ype T = $extype "tür"` ile adlandırılır (`UniformLoc`); `c_bindings` C'deki türle
    birebir aynı yazılışı ister, tanımadığı türü de hata sayar.
  - M008: `os/diag` ve `os/selftest_fixture` yalnız kabukta ve adı yazılı etki dosyalarında serbesttir. Her `src/os` yüzü
    sınıflandırılır.
  - `[airlock] files` boştur: `g1ofg0`/`g0ofg1` hiçbir dosyada kullanılmaz.
- **Katlama ve klasör kopyası düzeltmeleri (kullanıcı kararı 2026-12-22, BUG-051, BUG-052).**
  - Katlama ofsetlerini yalnız `folds_apply_edit` kaydırır, metin düzenlemesi başına bir kez. Geri alma ve yineleme de tek
    düzenleme sayılır: ortak baş ve sonun dışındaki aralık, belirsizlikte iki imleçten öndeki. Yükleme tabloyu temizler.
  - Klasör kopyası ya bütündür ya da geri alınır. İçindeki sembolik bağ atlanır ve günlüğe yazılır; kopya yalnız kendi açtığı
    kökü siler (`CopyNotMade` / `CopyMadeOnly`). Geri alınamazsa günlük `partial_copy_left` der.
- **Klasör okuma hatası ve katlamanın satırı (kullanıcı kararı 2026-12-22, BUG-053, BUG-054, BUG-055).**
  - Kırılan klasör okuması "son" sayılmaz: `DirNext` ve `DirEntry` doğrusaldır, hata `IngressError` taşır. Kopya geri alınır;
    silmenin sonucunu kökün kendi `rmdir`'i söyler; okuyanlar eldeki girdileri kullanır ve kesilmeyi günlüğe yazar; izleyici
    eksik olduğunu bildirir. Test, sistem çağrısının hatasını `ptrace` ile üretir (ATS035 yeni C dosyasına izin vermez).
  - Katlama kendi satırının başına bağlıdır; satır silinir ya da önceki satıra bağlanırsa düşer. `folds_apply_edit` silmeyi
    baytlar gitmeden, eklemeyi geldikten sonra ister; geri alma ikisini sırayla sorar.
  - Geçmiş hücresi katlama tablosunu taşır (katlama başına 4 bayt, katlama yoksa `None_vt`). Geri almada yalnız geri gelen
    satırların katlaması görüntüden eklenir, ötekilerde kullanıcının bugünkü seçimi kalır. Aralığın hemen ardındaki satır,
    önceden satır başı değilse geri gelen satırdır.
  - `doc_wrap` seçili baytlara dokunmaz, yalnız imleri ekler.
- **Açılamayan ve eksik okunan klasör (kullanıcı kararı 2026-12-22, BUG-056, BUG-057, BUG-058).**
  - Klasör açmanın nedeni çağrının içinde `errno`'dan bir kez okunur: ENOENT ve ENOTDIR "yok", öbürleri `IngressIoFailed`.
    `DirOpening(l)` tutamacın boş olup olmadığını tipte söyler.
  - Kesilen ya da açılamayan klasör arama kataloğunu `IxCoverCut` yapar; okunan notlar kalır.
  - Kesilen aramada bulunamayan bağ yol vermez (`AnswerResolveUntold`): not açılmaz, neden bildirim satırında söylenir. Not
    bulunduysa arama kesik olsa da açılır.
  - Kesilen bağ aramasının günlük satırını kapı değil soran yazar; çizim aynı bağ için onu yalnız ilk kesilişte yazar.
- **Ham sözcük, kapasite ve sınırlar (kullanıcı kararı 2026-12-22, İlke bölümü, BUG-059, BUG-060).**
  - C'nin verdiği `int` çağrıldığı satırda `int_word` ile bir kez okunur; kapılar indeksli değer alır, sonucu girdiyle ilişkili
    döner (`checked_ix.hats`). Doymalı toplama kesin toplamı ya da ucu tipte söyler (`HELD`).
  - `StatRead` yolda ne olduğunu söyler: `StatDir`, `StatFile`, `StatFileUnsized` (boyu okunamadı, nedeniyle), `StatMissing`.
  - Satır tablosu yeniden kurulurken `BufN`'dir: her satırın yeri ve tablonun boyu kanıtlıdır.
  - `--fold-dump` çıktısını kabuk basar (`core_runtime/fold_dump`).
  - İzleyici (klasörde 20.000 girdi, yürüyüşte 1.000.000 klasör) ve bağ araması (12 düzey, klasörde 1.000.000 girdi)
    sınırda bir şey atladıysa `IngressTooLarge` ile kesik sayılır; tam sınırda biten bütündür. Klasör başına 64 alt klasör
    sınırı kalktı.
  - Sayaçlar: `plain_int_decls` 113 → 65, `pure_effect_calls` 99 → 89, `ignored_signals` 23 → 20, `capacity_branches` 11 → 7,
    `airlock_int_calls` ve `checked_narrowing` 1 → 0 (`a6bd7498` ve `a180cfc5` iletilerindeki 62 ve 101 → 91 yanlıştır).
- **Kalan işler dalgası (kullanıcı kararı 2026-12-22, d1–d5).**
  - İzleyici bir klasörde 1.000.000 girdi okur (`DIR_ENTRIES_MAX`, bağ aramasıyla ortak), en çok 20.000 klasör izler. Yukarıdaki
    "klasörde 20.000 girdi" geçersizdir. Tablo dolunca yürüyüş biter ve bu bir kez söylenir (`WatchTableFull`,
    `too_large`): sığmayan klasörler tek tek yazılmaz.
  - Satır tablosu kendi büyütme kuralını taşımaz: `bufn_reserve` iki katına, en çok `SZ_MAX`'a büyütür.
  - Meşgul bulunan örnek kilidi 50 ms sonra bir kez daha sorulur: sahibi pid'ini kilidi aldıktan sonra yazar.
  - C dizesi boyunca yürüyen döngü `airlock_string` ile `string(n)` alır ve `str_byte` ile okur; `cstr_byte` yalnız sabit
    sayıda okuma içindir, her çağrıda dizeyi baştan yürür.
  - `anth_die_*` satır basmaz, nedeni çağıran yazar. `log_*_at` makrodur: kaynak konumu işlevden geçmez.
  - Ağaç taraması `TreeCover` döner (`TreeWhole` ya da ilk nedeniyle `TreeCut`). Kesik listede görünmeyen seçim ve açık
    klasörler tam bir liste gelene kadar tutulur (`sel_unseen`, `dirs_unseen`), tam listede olmayan unutulur.
  - Kasa değişince eski kasanın ağaç satırları ve seçimi temizlenir (`tree_rows_clear`, BUG-061): açık klasörler yalnız yeni
    kasanın oturumundan gelir.
  - Uygulamanın günlük satırları `core_runtime/workspace_log`'dadır; M008 tablosunda yalnız `ui_common.dats` kaldı.
  - Katalog yürüyüşünde notlar ile damga yanıtları aynı sayıya indekslidir (`IxEntries(m,k)`): eksik damga tipte olamaz.
  - Satır çizimi yarıda kalırsa neden bildirilir (`event=visual_shaped`, beş `paint_*` nedeni), genişlik 0 kalır.
  - `mem_set_f32` baytların görünümünü ve `4*i + 4 <= n` kanıtını ister, C'de denetim yoktur. Yazı boyu yalnız `font_set_px_of`
    ile, tipli verilir: `font_set_px_val` kalktı.
  - Katlama tablosu `FoldColumn(t)`'dir, her yer metnin içindedir; düzenleme `FoldColumn(t) >> FoldColumn(t-x+y)` geçişidir.
    `folds_apply_edit` kalktı: silmeyi `folds_cut`, eklemeyi `folds_insert` sorar.
  - Bidi çalışma alanı `BidiWorkAt(n,m)`: açık seviye en çok 125, çözülmüş en çok 255. `bidi_raise_level_at` kalktı; örtük
    seviye, dizinin seviyesi (X10) artı artıştır. Seviye sütunu skaler başına 4 bayttır (bellek yerine CPU).
  - Yazı sütunları tiplidir: görsel sıra ve harf haritası `natLt(n)`, bağlı harf ağırlığı `GlyphComponents`, pencere düğümü `Nat`.
    GDEF sınıfları ayrıştırmada görüntüye bir kez bağlanır. `FontRunStatusOf(k)` adımın verebileceği durumları tipte söyler.
  - Yapılmayanlar: gömülü not günlüğü çizimde kalır (kabuğa çıkarsa basılma anı ve sırası değişir). `clips_push` derinliği
    (en derin zincir 9, ilk boy 16) `Rend`'in indekslenmesini, `PadEntry` hücre başına ayırmayı ister. 2^30 satır sınırı
    testsizdir (M004 özel dosyayı teste kapatır).
  - Sayaçlar: `plain_int_decls` 65 → 59, `pure_effect_calls` 89 → 79, `ignored_signals` 20 → 19, `capacity_branches` 7 → 6.

- **Kernel kilitli (kullanıcı kararı 2026-12-23).** Bellek sırası ATS2'de kanıtlanamadığı için kilitsiz protokol kalmadı,
  `lock_free_memory_order` varsayımı silindi. Yukarıdaki CAS, tavan ve atomik sıra notları geçersizdir.
  - İşçi halkaları, yığınların uzak bırakma listeleri, arenanın ortak sözcükleri ve bir kez başlatma mutex altındadır. Hücreler
    düzdür; yalnız kilidin verdiği doğrusal izinle (`RingHeld`, `HeapHeld`, `ArenaHeld`, `PoolStartHeld`) okunup yazılır. İznin
    kurucusu dosyanın geri kalanında görünmez. Aynı anda en çok bir kilit tutulur, altında günlük yazılmaz ve ayırma yapılmaz.
  - İşçi, iş halkasının kilidine bağlı koşul değişkeninde uyur. Halkaya kilit altında bakıldığı için uyandırma kaybolmaz. Boş
    işçi öbür halkaları yoklamaz: başkasının sonradan biriken işini yalnız uyanıp iş ararken çalar.
  - Bir kez başlatmanın kanıtı yığın numarasıdır: yığını olan iş parçacığı başlatma kilidinden geçmiştir. Küçük blok ayırmanın ve
    kendi yığınına bırakmanın sık yolu kilit almaz.
  - Kalan atomikler yalnız sayar ya da numara dağıtır, hepsi `relaxed`'dır: istatistik sözcükleri, ana iş parçacığı ve satır
    sahipliği, sayım anahtarı, yığın ve segment numarası, çizim ve yazı kaynağı numarası. Veri yayımlayan atomik eklenmez.
  - Kilit başına bir önbellek satırı: kilit ve koruduğu küçük alanlar kendi satırını doldurur (`_Static_assert`). Havuza ya da
    arenaya tek genel kilit konmaz.
  - `ANTH_CACHE_LINE` (64, 128, 256) derlemede işlemciden ya da `-DANTHRACITE_CACHE_LINE` ile gelir; tanımsızsa derleme durur,
    çünkü ayrı değerle derlenen iki birim aynı hücreyi ayrı yerde görür. `-DANTHRACITE_MARCH` verilmezse `native`'dir; başka
    hedefte satır boyu derleyen makineden okunmaz, 64'tür.
  - Sayaçlar: `ignored_signals` 19 → 18, `[[nonterminating]]` 5 → 3, `tcb.toml` varsayımı 11 → 10.

- **Beşinci dalga: §2–§5 (kullanıcı kararı 2026-12-23).** Yukarıdaki notlarla çelişen yerde bu madde geçerlidir.
  - **Glif koordinatı** ±(2^29−1)'dir (`GlyphCoord`). Tek kapı `glyph_position_checked`; negatifleme ve iki koordinatın
    toplamı ya da farkı sınanmaz. `glyph_run_multiple` sayısının sığdığı çağıranın kanıtıdır, çalışırken ret yoktur.
  - **Yerinde yerleşim** değişen son satırda, eskisiyle aynı yerde bitiyorsa durur. Metin düğümünün boyu katlanmış satırda
    da yerleşimindir; katlama taraması yalnız kendi boyu olanı (resim, gömü, blok matematik) sıfırlar (BUG-063).
    `Reflowed` tek koordinattır, −1 "yerleşimi baştan kur" demektir.
  - **OpenType düzeni** ret günlüğü yazmaz: altı satır kalktı, nedeni var olan plan ve önbellek hatası taşır.
  - **CFF** FreeType 2.14.3 `FT_LOAD_NO_HINTING` ile aynıdır. Çizilemeyen glif boş kalır, nedeni günlüğe yazılır. Bilinçli farklar:
    `random` reddedilir; `endchar` içindeki örtük `seac` yapılmaz; taşan koordinat ve aritmetik uçta kalır (FreeType sarar);
    sınır 3000 nokta ve 512 konturdur; dolu yığına itme ve olmayan altprogram atlanır; işleneni eksik flex yığını boşaltır;
    `put`, `get`, `index`, `roll` aritmetikten gelen tam sayıyı da alır; 8192 katı aşan matris reddedilir; altıdan az sayılı
    FontMatrix yok sayılır; son kontur bir kez kapanır.
  - **Eksen dışı ölçekli bileşen ofseti** FreeType'ın tamsayı CORDIC'iyle hesaplanır (`font_hypot`), aralıklar tiptedir.
  - **Genişlik tablosu** tipli satırlardır; arena ofsetinin kanıtı satırın tipindedir, isabette sınama yoktur.
  - **Kırpma** yığını yoktur: önceki kırpmayı çağıran taşır. Eksik ya da yanlış `pop` derlenmez. Kırpma değişmesi çizim çağrısı
    açmaz; makas yalnız kenarı kesen dörtgende yer değiştirir.
  - **Görsel dokusu** dosya damgasıyla tutulur, en çok 48'dir; o karede görülen doku atılmaz. `MediaIndex(n)` düğüm tablosunun
    boyuyla indekslidir, tablo değişince bırakılır.
  - **Arama** çekirdeği günlük yazmaz: fazla büyük kaynak sonuçta durum olarak taşınır, kabuk basar.
  - **İzleyicinin tablosundaki her yol**, yazıldığı anda o klasörü gösteriyordu. Bir klasör gelince ya da gidince o yolun altı çekirdeğe
    yeniden sorulur (`inotify_add_watch` aynı klasöre aynı numarayı verir); çerez eşlemesi ve zamanlayıcı yoktur. Yok olmuş klasör
    (`ENOENT`, `ENOTDIR`) izleyiciyi eksik yapmaz, izlenemeyen yapar; onun nedeni klasörün açılıp açılmadığından çıkarılır
    (`WatchKernelFull`). Kökün yolundaki her ad yalnız kendi adının değişmesi için izlenir, biri değişirse izleyici tam olmadığını
    söyler. Listelenemeyen bir üst klasörün (ör. izni 711) adı izlenemez: bu günlüğe yazılır, ağacın kendisi izlenmeyi sürdürür.
  - **Silme** yolla değil açık klasörle çalışır (`open_dir_in`, `unlink_in`, `remove_dir_in`): her ad, açılmış klasörün
    içindeki addır ve sembolik bağ açılmaz. Kök ya da alt klasör son anda bağa çevrilse de bağın gösterdiği yere dokunulmaz.
  - **Sekme kapanınca** bölmesi ve geçmişi onunla gider (`tab_forget`); klavye, fare ve ağaçtan silme aynı kuralı kullanır.
    Notu kaydedilemeyen ya da silinemeyen sekme açık kalır, kaydı değişmez.
  - **Not kopyasının klasörünü** yalnız yazan istek açar, okuyan ve silen `stat`'lamaz.
  - **Arena:** büyük segmentin `page_class[0]`'ı "küçük sayfa istendi" demektir ve yalnız önbellekten gelen alanda okunur.
  - **Süreç yarışları** zamanla değil `ptrace` duraklarıyla sınanır.
  - **Yerinde açma (BUG-062):** eski not önce kaydedilir (`app_tab_leave`); kaydedilemezse yeni not açılmaz, neden bildirim
    satırında yazar. Açılmayan not geçmişi ilerletmez.
  - **Kapalı sekme önbelleği:** yerinden çıkan belge, metni diskteyse ve izleyici tamsa girer; dışarıda değişince düşer.
  - **Not yazma karşılaştırmayı yazdıktan sonra da yapar** (`NeedReplace`). Yeni metin notun klasöründe geçici bir
    ada (`os/beside_names.sats`) yazılır, damgası orada alınır, sonra iki dosya tek adımda yer değiştirir (`renameat2`, `RENAME_EXCHANGE`). Yerinden çıkan
    dosya karşılaştırılan metin değilse geri konur ve sekme çakışmaya düşer; yeni notta ad dolmuşsa üzerine yazılmaz. Sistemin yanıt
    vermediği soru "hayır" sayılmaz: geri konan dosyanın kimin olduğu bilinmiyorsa hiçbiri silinmez, adın boş olduğuna iki ayrı
    yanıtla karar verilir. Geri konamazsa notta yeni metin vardır, öbür programınki kurtarılan notta (`NoteReplaceBoth`).
    Dosya sistemi yer değiştirmeyi bilmiyorsa not önce kendi adından alınır, yeni metin o adı ancak boşsa alır (`renameat2` ya da
    `link`); arada ölen programın notu sonraki açılışta adını geri alır. Bunları da bilmeyen dosya sisteminde metin, yalnız ad boşken
    açılan yeni bir dosyaya kopyalanır (`name_taken`): `rename` ile üzerine yazılmaz. Kopyanın damgası karşılaştırmadan önce
    alınır, başkasının yazdığı bizim sayılmaz; yarıda ölen programın bütün metni yanındaki dosyadadır. Kapanmayan tek durum: notu
    önceden açmış bir programın, son karşılaştırmadan sonra aynı dosyaya yazması.
  - **Yarım kalan kaydın bıraktığı metin kaybolmaz** (`ingress/note_recovery`). Kayıt, notun yanında bekleyen hiçbir dosyanın üzerine
    yazmaz: metni notta da olan silinir, yalnız kurtarma kopyasında olan bekler (kopya bellektedir), hiçbir yerde olmayan
    `<not> (kurtarılan).md` olur. Kasa açılırken notlardan önce bütün klasörlere aynı kural uygulanır ve bildirim satırı kurtarılan
    notu söyler. Tarama 30.101 klasörde açılışa 195 ms ekler (sıcak önbellek, klasör başına 6,5 µs).
  - **Kendi yazımımız** o damga ve değişiklik sayısıyla (yer değiştirmede iki, adlandırmada bir) tanınır; damga dosya nota
    dönüşmeden alındığı için başkasının olamaz. İzleyici olay kaçırırsa bütün damgalar ve kapalı belgeler bırakılır.
  - **Temiz sekme** kaydedilirken not okunmaz; okunamayan not temiz sekmenin kapanmasını engellemez.
  - **Oturum ve tercihler** ilk değişiklikten 1,5 sn sonra, yalnız baytlar farklıysa yazılır; kasa değişimi ve kapanış beklemez.
  - **Arama kataloğu** yalnız izleyici tamken korunur; kesik liste "kısmi sonuç" bilgisini taşır (`CatalogCut`).
  - **Metninden ayrı duran aralık** (tablo sözcükleri, tarama uçları) okunduğu yerde bir kez sınanır: `buffer_append_sized`
    `RangeCopied` ya da `RangeOutside` döner, her çağıran iki kolu da işler. Sınır metnin uzunluğudur, kapasite değil. Metnin
    tamamı (`buffer_append_all`) ve bir yerden sonrası (`buffer_append_rest`) reddi olmayan kanıtlı kopyalardır. Reddi kabuk
    yazar (`event=stored_range`); `ui_workspace/common` günlüğü içeri almaz, M008 tablosu boştur. Aramada yolu bozuk kayıt
    aranmamış sayılır; bozuk kasa tablosu `vaults.json`'a yazılmaz.
  - `mem_set_i32`, `buf_fill` ve `bufn_zero` kalktı; testler `tests/support/test_fill.hats` kullanır.
  - Yapılmayanlar: OVERLAP bayrakları (hiçbir yüz kullanmıyor), kelime glif önbelleği, fark temelli geri alma, tembel sekme
    yükleme, kirli sekmede damgayla çakışma denetimi, tmpfs'te `fsync`'i kaldırma, tuşları toplu yazma.

- **İlke başlığındaki eksikler (2026-12-23):** `ats_purity.toml` tablolarındaki kalan yerler tek tek kapatıldı.
  - **İşçi havuzu değiş tokuşla çalışır:** `workers_submit` yer yoksa işi geri verir (`Option_vt`), `workers_take` ve arama
    bölmeleri boşsa `None` döner. Boş göz `JobNone`, `ResultNone`, `SearchResultNone` kurucularıdır, bellek tutmaz. "Oldu mu"
    `bool`'u yoktur, sonucu işlemeyen çağıran derlenmez.
  - **Ingress sonucu** beklenmiyorsa bile okunur: `ingress_told` nedeni yazar ve sonucu tipte döner.
  - **Ret durumu taşıyan sonuç** hazır değildir: `GlyphPositionStatusOf(b)`; `PositionReady` ile ret kurulamaz.
  - **Sekiz arena durması kalır** (`arena_fault_die`): bozulmuş yığında sonuç dönmek, bozuk belleği nota yazmak olabilir. Süreç
    nedenini yazıp durur.
  - **Kapasite dalı yoktur:** `word_at`, `font_text_cache`, `byte_or_zero` ve `record_at` uzunluğa bakar.
  - **Sarma işi** ham sözcük tablosu değil, 32 satırlık tipli `WrapLine` dizisidir; işçi satırlarının yerini aynı diziye yazar.
    Satır, konum ve ölçü tipte olduğu için eski ret kolları (`negative_line`, `beyond_lines`, `beyond_text`) yazılamaz.
  - **Tablo satırları** ham dört sözcük olarak dolaşmaz: `meta_at` satırı kanıtlar, her okuyucu kendi sözcüğünü ayrıştırır.
  - **Koşunun kalemi** `RunPen`'dir (±2^30, 26.6). Daha geniş koşu `FontRunOverflow` ile reddedilir; sınır eskiden int'in
    ucuydu, ikisi de bir satırın en büyük genişliğinin üstündedir.
  - **İmleç isabeti** doğal sayıdır: satır başının soluna taşan kenar imleci başa koyar; bunun `int_range` satırı kalktı.
  - **BMP başlığı** alanları okunduğu yerde istenen aralığa göre sınanır (`hdr_field`), aralık dışı değer hiç dolaşmaz.
  - **Düz `int` kalan yerler:** C'nin döndürdüğü int'in tek okuyucusu (`int_word`), bellekteki 32 bitlik sözcük
    (`bufn_get32`) ve Type 2 charstring'in 16.16 sayısı (`Cff16`). Üçünde de 32 bitin her değeri geçerlidir.
  - **Sonlanmayan üç döngü** programın kendisidir: `frame_loop` pencere kapanana, `worker_loop` süreç bitene kadar sürer;
    `push_result` ana iş parçacığının halkayı boşaltmasını bekler. Sınırlı deneme sonucu düşürürdü.
  - **Yığını büyüten dört özyineleme** kalır: her birinin derinliği tipte sabit bir sayının altındadır (12, 8, 6, 13).
  - **Lint netleşmesi:** bir sorunun yanıtını yalnız tipteki indekse çeviren `case`, değeri boş kuruculara çeviren
    `if` ve hiçbir çağrının sağlayamayacağı koşullu bildirim (`arith_unproven_*`) artık sayılmaz.
  - **Çekirdek basmaz, bildirir:** yazı tipi, OpenType, belge ve ayrıştırıcı bulduğu bozuk değeri veri olarak bırakır
    (`FontReport`, `TableFault`, `WorkReport`), yaptığı işi `WorkTally`'de sayar. Yalnız `core_runtime/work_publish.dats` basar ve
    başarım sayacına yazar. Satır metinleri aynıdır; bir kısmı artık olay anında değil, kabuk yayımlarken çıkar.
  - **Belgenin işi doğrusaldır:** `doc_free`, `tabs_free` ve `cache_free` kalan işi `PendingWork` olarak geri verir; onu
    yayımlamayan ya da ileri vermeyen çağıran derlenmez. Düzen, belgenin işini çizdiği Font'a taşır.
  - **"Eşleşme yok" ile "tablo görüntünün dışında" ayrı yanıttır:** ayrıştırılmış bir bağlam, dizi, bağ ya da cihaz tablosunun
    sözcüğü görüntüde yoksa koşu nedeniyle reddedilir; eskiden eşleşme yok sayılıp sürdürülürdü. Sağlam yazı tipinde bu yol
    çalışmaz. Durumdan `TableFault`'a çeviri tipin tam kapsamasıyla güvencededir; bozuk yazı tipini baştan sona geçiren test yoktur.
  - **Tablonun uzunluğu ayrıştırılmış kayıttadır:** bağlam kümeleri, bağ kuralları, dizi glifleri, pencerenin girdi sayısı ve
    bağlam zincirinin uzunluğu tiptedir; sorgu yeniden sınamaz.
  - **Yalnız silen Multiple araması** alt tablosuz tutulur; sayısı yüzün önbelleği kurulurken bir kez bildirilir.
  - **Satır ve düzen tabloları** ham bayt değil tipli dizidir (`LineTableOf`, `Layout`): okunan satır başı ve kayıt sınanmaz.
    Düzenlemeyle kayan satır başı kaydığı yerde bir kez sınanır (`line_moved`); yeri aşan düzen bir kez bildirilir.
  - **Görsel satır tablosu** da tipli dizidir (`RowColumn`, `RowLines`). Ham sözcük yalnız işçinin kaydındadır ve tek kapıda
    ayrıştırılır (`row_words_read`): bozuk kayıt bildirilir, satır beklemede kalır; eskiden saklanıp okunurken reddedilirdi.
    Araya ekleme satır tablosunu kopyalamaz, eski yer `before` alanındadır; düğüm indeksinin yeri yeni tabloya geçer.
  - **Şekillendirmenin yığın ayırmaları** (`shape_heap_allocs`) yalnız `ANTHRACITE_PHASE_PROBE` hata ayıklama derlemesinde
    sayılır (kullanıcı kararı, 2026-12-24): kabuk karenin toplamını görür, şekillendirmenin payını ayıramaz. Release'de sayaç 0
    basar, bütçe satırı kalktı; ayırmaları toplam `heap_allocs` bütçesi korur. ATS024 istisnasına yalnız okuyan
    `performance_here` eklendi, yine yalnız `#else`'siz bayrak bloğunda. `pure_effect_calls` tablosu boştur.
  - **Kırık skaler pencere** sıfıra kırpılmaz, reddedilir (`AnalysisOffsets`, `reason=plan_paragraph`). Atlas yüklemesi
    `GL_UNPACK_ROW_LENGTH`'i kendisi kurup geri alır (`rend_tex_sub_bufn`).
  - **Bozuk GDEF, GSUB ya da GPOS** yalnız o tabloyu düşürür (kullanıcı kararı, 2026-12-24, BUG-067): yüz o tablosu yokmuş
    gibi şekillenir, nedeni önbellek kurulurken bir kez basılır (`event=face_table`). Eskiden yüzün bütün önbelleği reddedilir,
    satırdaki sağlam yüzün metni de çizilmezdi. GSUB'suz Arapça da artık çizilir, harfleri birleşmez. Önbellek kurulduktan sonra
    değişen görüntü eskisi gibi reddedilir. Düşen tablolar `NativeCacheAccepted` içinde doğrusal bir listeyle taşınır.
  - **İmleç satırının yüksekliği** yalnız kaynağının satırlarıdır (BUG-068): o satırda çizilmeyen görsel, gömü ve matematik yer
    tutmaz. Seçimde bu yalnız seçimin başladığı satırdır; öbürleri yüksekliğini korur, yoksa sürüklenen seçim satırları
    işaretçinin altından kaydırırdı. Yerleşim önbelleğinin anahtarı bu satırı da taşır (`RawLines.edited`).
  - **Yukarı ve aşağı** sabit bir satır boyu değil, komşu görsel satır kadar gider (`visual_row_beside`, BUG-069): eskiden satırdan
    yüksek bir satırda aşağı tuşu aynı satıra düşüyordu. Bir görselin ya da gömünün üstüne sürüklenen seçim çapasını korur.
- **Adaptörler** (plan 2026-12-24'te onaylandı): ekran kartına, pencereye ve işletim sistemine dokunan kod ortak yüzlerin
  arkasındadır; arka uç derlemede seçilir (`cmake/Backend.cmake`: `ANTHRACITE_BACKEND`, `ANTHRACITE_WINDOW`).
  - **Ortak yüzler:** `src/gfx` (çizim), `src/win` (pencere, girdi, pano), `src/os` (dosya, süreç, izleyici, kilit, günlük).
    Hiçbiri kütüphane ya da sistem çağrısı adı anmaz. Durum türü (`Rend`, `Plat`, `Watcher`, `LockHold`) arka ucun `*_state.sats`
    dosyasındadır; onu yalnız ortak yüz içe alır (M009, `BACKEND_DOORS`).
  - **Yetki türü artmadı:** çizim ve pencere yetkisi doğrusal `Rend` ve `Plat` değerinin kendisidir. İkisi saydam tür olunca onaylı
    `assume` listesi 10'dan 8'e indi. İşletim sistemi yetkisi `Ingress`'tir; izleyicinin arka ucu onu görmez, `ingress/watch.sats`
    ister.
  - **Açılış tipli yanıt verir:** `plat_open` ve `rend_open` "hazır" ya da "reddedildi (neden)" döner; `plat_ok` ve
    `texture_is_valid` soruları kalktı.
  - **Doku** çıplak sayı değil `Tex`'tir ve çiziciyle bırakılır: yüzün eski dokusu bir sonraki kullanımda, çizici elindeyken silinir.
  - **`swap_paths(a, b)`** sonrasında `b`, `a`'nın o andaki içeriğini tutar. Sözleşme böyle yazılınca başka bir programın yazdığı notu
    ezmeme güvencesi `renameat2` olmayan sistemde de kurulabilir.
  - **Kapanma sinyali** olaya dönüşür: C'deki bayrak her çeviri biriminde ayrı kopyaydı, ingress'in okuduğu kopya hiç yazılmıyordu.
    Artık tek gerçeklemesi vardır (`os/stop_signal.sats`).
  - **Bekleme ortaktır** (`os_posix/wait.sats`): X11 ve Wayland penceresi aynı `poll`'u kullanır. Kapatma isteği bayrağa bakıldıktan
    sonra, `poll` uyumadan önce gelirse bir sonraki olaya kadar fark edilmiyordu (BUG-070); sinyal işleyicisi artık beklemenin
    dinlediği bir boruya da yazar. Yalnız ilk istek yazılır: boş boruya yazmak ne bekler ne hata verir, `errno`'ya dokunmaz.
    `pselect` seçilmedi: sinyali başka iş parçacığı alırsa ana iş parçacığını uyandırmaz.
    `descriptors_listen` aynı anda altı tanıtıcı dinler (Wayland panosu borularla çalışır); X11'inki onun tek bağlantılı halidir.
  - **İşlemciyle çizim önce bir liste tutar** (`gfx_cpu`): `rend_*` piksele dokunmaz, ilkeli listeye ve dokunduğu 16 satırlık bantların
    64 bitlik özetine yazar. Kareyi yüzey isteyince yalnız özeti değişen bantlar boyanır; imlecin yanıp sönmesi bir-iki bant boyar.
    Özet, dokunun içerik damgasını ve bulanıklığın okuduğu karenin özetini de kapsar. Kare yüzeye kopyasız, doğrusal ödünç verilir:
    ödünçteyken çizilemez, geri verilmeden bırakılamaz. Dönen her tampon kendi yaşını sorar ("bundan sonra hangi satırlar değişti").
    - Bant yüksekliği ölçülerek seçildi: 32 satır, tek satır değişince yaklaşık üç kat komut harcıyordu.
    - Tek çekirdekte kalır. Bulanık karenin sütun toplamı, yarıçap kadar yukarıdaki satırınkinden bir satır eksiltip bir satır
      ekleyerek bulunur. Tek yakalamalı kare yukarıdan aşağıya boyanır, karenin kopyası yerine yalnız bulanıklığın okuyacağı son
      satırlar tutulur. En pahalı kare (3840×2160, bulanık) 19,7 ms'den 10,2 ms'ye, bellek 76 MB'tan 46 MB'a indi (Ryzen 9 7900X3D,
      `-march=native`). `--march x86-64` ile aynı kare yaklaşık 23 ms'dir. Komut ve bellek sınırı `performance_budgets`'tadır,
      derlenen işlemciye göredir.
    - Piksel deposu `BufN` değil türlü dizidir: `BufN` döngülerini derleyici vektörlemiyordu.
  - **Klavye haritası ve ölü tuşlar libxkbcommon'suz okunur** (`win/keymap`, `win/typing`); X11 ve Wayland aynı `win/key_symbol`'ü
    kullanır. Beklenen yanıtlar libxkbcommon'dan bir kez üretildi (`tests/win/data`, üreten `tests/win/keyboard_oracle.py`). Kapsam Latin
    ve Arap yazısıdır. Harita dış metindir: her okuma aralığının içinde kalır, bozuk metin adlı bir ret verir.
  - **İşlemcileri soran kod** işçi havuzundan ayrıldı: `os/machine.sats` "kaç çekirdek boş, bu çekirdeğe ne kadar önbellek düşer,
    çekirdek ne kadar meşgul" sorularını yanıtlar; `/sys`, `/proc/stat`, `cpu.max` ve ilgi kümesi `os_linux/base/machine_linux.dats`'tadır.
    Havuz CPU numarası görmez; w işçisi w çekirdeğindedir.
  - **Bağlanamayan gölgelendirici** boş pencere değil ret verir (`GlRefused` → `RendNoDevice`, günlükte
    `event=display_error … error=cannot_open_renderer`).
  - **C sınırı taşındı, büyümedi:** ATS035'e dar bir taşınma izni eklendi (kullanıcı onayı 2026-12-24; koşulları `docs/skill.md`).
    Dalga 0'da C gövdesi 2827 satırdan 2777'ye, bağlanan ad 520'den 505'e indi; döngü sayısı 83'te kaldı (testlerle birlikte).
    Yeni bir arka uç dizini ilk sınır dosyalarını yalnız C'siz bildirimlerle açabilir (kullanıcı onayı 2026-12-24).
  - **Sistemden istenen her ad** `tools/lint/os_calls.toml` tablosundadır; bir sisteme özgü adın hangi dizinde
    kullanılabileceği ve öbür sistemdeki karşılığı satırında yazar.
  - **C başlıkları yalnız POSIX.1-2008'i açar:** derleme `-D_XOPEN_SOURCE=700` kullanır; `_DEFAULT_SOURCE`, `_GNU_SOURCE` ve
    `-Wno-implicit-function-declaration` kalktı, bildirilmemiş bir işlev derlemeyi kırar. POSIX dışı adların (`madvise`,
    `sched_getcpu`, `syscall`) bildirimi, onları kullanan `os_linux` yüzündedir ve `c_bindings.py` ile karşılaştırılır. Tek
    istisna geliştirici aracı `perf_sampler.c`'dir.
  - **Çalışma zamanı çekirdeği** işletim sistemine yalnız `os/memory.sats`, `os/threads.sats`, `os/counters.sats` ve
    `os/machine.sats` üzerinden ulaşır. Bellek ve iş parçacığı istekleri kutusuz, tipli yanıt verir; işlenen her aralığın ayrılan
    bölgede kaldığı tipte kanıtlıdır. `kernel.cats` hücre deposunu, kilitleri ve atomik erişimcileri tutar, sistem çağrısı yapmaz.
    Program saati ile çekirdek saati aynı gerçeklemedir (`monotonic_time`). Önbellekten gelen büyük bölgenin boyu ayrılan bölgeyi
    aşıyorsa program "cached span header" satırıyla durur; eskiden ipucu denetimsiz verilirdi.
  - **Kayıt** ancak bütün baytlar yazılıp `fsync`, `close` ve `rename` başarıyla döndüğünde yapılmış sayılır; hangi adım düşerse
    düşsün eski dosya olduğu gibi kalır. Eskiden `fsync` ve `close` hatası yutuluyordu. Sinyalle kesilen ya da kısa kalan yazma
    sürer (en çok 4096 kesilme).
  - **Tek kopya kilidi** sürecin değil, açık dosyanındır: `fcntl(F_OFD_SETLK)`. Kilidi alan tanıtıcı kapanınca biter;
    `instance.lock`'un başka yoldan açılıp kapanması (klasörü kopyalamak, dosyayı not diye açmak) onu düşürmez, düz `F_SETLK`'de
    düşürürdü. Kilit doğrusal bir değerdir (`LockHold`), tam bir kez geri verilir. Komut POSIX.1-2024'tedir; başlıklar
    `_XOPEN_SOURCE=700` altında adını gizlediği için sayısı (37) `instance_lock_c.sats`'ta yazılıdır. `flock` kullanan eski sürümle
    yenisi birbirinin kilidini görmez.
  - **OpenGL ve GLX** arka uçlarında C'de yalnız ATS'in söyleyemediği iki satır kalır: tampondaki yerin işaretçi olarak verilmesi ve
    `glXGetProcAddressARB`'den gelen işlevin çağrılması. Sürücü nesnelerinin adları ayrı soyut türlerdir, GLX bağlamı doğrusaldır;
    "yok" ve "derlenmedi" yanıtları ATS'te karara bağlanır. Bağlam açılamayınca boş bağlam etkin yapılmaya çalışılmaz: o çağrının
    doğurduğu `event=x_error … error_code=8` satırı günlükten kalktı, asıl ret satırı (`gl_context_create_failed`) durur.
  - **X11 penceresi** ATS'tedir; C'de yalnız istemci iletisinin adsız birliğini okuyan satır kalır. Olayın türü bir kez okunur,
    anlamı ve panonun hangi biçime ne vereceği saf işlevlerdir (`x11_decode`, `x11_selection`). Bekleme iki tanıtıcılı tek
    `poll`'dur (`epoll` kalktı): kapanan ya da bozulan dosya izleyicisi bir kez uyandırır, bir daha beklenmez; eskiden sonraki her
    bekleme hemen dönerdi. 63 bayta sığmayan tuş metni boş sayılır; eskiden Xlib'in yazmadığı baytlar metin sanılırdı. Panonun
    atomları her yanıtta değil, açılışta tek soruda istenir.
  - **İşlemciyle çizilen kare X11 penceresinde** (`surf_cpu_x11`): pencere ekranın varsayılan görselini kullanır (TrueColor, 24 ya da
    32 bit, `ff0000/ff00/ff`); uymayan görselde pencere açılmaz, nedeni günlüğe yazılır. Değişen satırlar sunucunun tuttuğu bir
    resme yollanır, pencere ondan **tek istekle** doldurulur: büyük kare sunucuya çok parçada gider ama yarım kare görünmez. `Expose`
    pikselleri yeniden yollatmaz, resimden doldurtur. MIT-SHM, gerçek bir sunucuda ölçülmüş bir gerek çıkana kadar yok.
  - **Wayland penceresi** (`win_wl`) bileşimciyle kendi soketinden, yalnız POSIX ile konuşur; libwayland ve libxkbcommon yoktur.
    Protokol, soketsiz sınanan saf bir istemcide çözülür; protokolün her sayısı tek dosyadadır (`wl_proto.sats`) ve bir test onu
    protokolün XML'iyle karşılaştırır. Gösterilemeyen kare kaybolmaz: bileşimci yazılanı alınca ya da bir şeyi geri verince pencere
    yeniden çizim ister. Kırık boru işareti (`SIGPIPE`) bir işleyiciyle karşılanır, çünkü yok sayılan işaret açılan programlara
    miras kalır. Ölçek değişip piksel boyu aynı kalınca gösterilen kare yeni ölçeği alır, yenisi beklenmez.
    - Pencere büyütülmeden önceki boyunu saklar; bileşimci boyutu bıraktığında ona, baştan büyütülmüşse açılış boyuna döner.
    - Belleği verilmeyen kare, geri dönecek tampon yoksa 250 ms'den 4 s'ye katlanan aralıklarla yeniden denenir. Başka hiçbir
      bekleyişe zaman aşımı girmez.
  - **İşlemciyle çizilen kare Wayland penceresinde** (`surf_cpu_wl`): her yer, tamponundaki çizimin yaşını tutar; tampona o yaştan,
    bileşimciye pencerenin gösterdiği kareden sonra değişen satırlar gider. Kare en az kopya isteyen boş yere yazılır; hiçbir şeyi
    değiştirmeyen kare gönderilmez. Yetmeyen bellek dörtte bir fazlasıyla yenilenir.
  - **Çizilen tampon alfa taşır:** bulanıklık altındaki alfayla karışır. Wayland'de kart `ARGB8888`'e çizer, bileşimciye `XRGB8888`
    denir. İşlemciyle OpenGL'in farkı `cpu_drawing_matches_gl`'in sınırındadır: düz dolgu ve metinde 1/255, kenar yumuşatma ve
    bulanıklıkta 2/255. AMD (`radeonsi`) yarım piksele düşen kenarı öbür tarafa verir: `flat` sahnesinde 163 piksel.
  - **OpenGL karesi Wayland penceresinde** (`surf_gl_wl`): bileşimcinin kullandığı kartın render düğümünde GBM tamponuna çizilir ve
    dmabuf olarak verilir; karşılanmayan her durumda pencere adlı bir günlük satırıyla açılmaz. Ek bekleme ya da çit yoktur, çünkü
    NVIDIA'da kilit, Mesa'da çekirdeğin örtük eşitlemesi yetiyor (ölçüldü). Bir yüzeyin en çok üç tamponu bileşimcide olur, çünkü
    Mesa dördü de kilitliyken okunan tamponun üstüne çiziyor. Yüzey yeni boyutu kare başlamadan öğrenir (`surface_fit`).
  - **İşletim sistemi yüzünün sözleşmesi** `tests/os/*_contract.hats`'tadır ve iki kez derlenir: gerçek arka uçla ve
    `tests/os_memory`'deki, saf ATS ile yazılmış bellekteki sistemle. Yeni bir arka uç bu sözleşmeyi geçer; tutmadığı cümle
    koşucusunda adıyla yazılır, onarılınca listeden çıkar. Notun yerine konması bellekteki sistemde her çağrıda bir arıza ve her
    çağrıdan önce başka programın bir işiyle sınanır; bilinen açık durumlar `memory_replace_contracts.dats`'ta (`Hole`) listelidir.
  - **Öz sınama belleği** pencere açılmadan önce ve kapandıktan sonra ölçer: pencerenin tuttuğu şeyler geç gelebilir (bileşimcinin
    klavye haritası), pencerenin kendi sızıntısı da görülür.
  - **Öz sınamanın bellek sınırı çizici kapandıktan sonra ölçülür**: işlemciyle çizimin karesi ve dokuları programın belleğindedir,
    OpenGL'inkiler sürücünündür. Sınır 12 MiB'den OpenGL'in 128 KiB'lık köşe tamponu düşülerek 12451840 oldu, yani OpenGL için
    eskisiyle aynı; çizimin payı `drawing=` diye ayrıca yazılır. Çizilmiş yazı tipi `font_close(f, r)` ile kapanır, dokuları da gider.
  - **Testler kareye `support/frame_pixels.sats` ile bakar**: gerçeklemesi çizime göre seçilir, piksel testleri iki çizimde de koşar.
  - **Tek dosya** (`ANTHRACITE_MUSL`, `cmake/Musl.cmake`): işlemciyle çizen program musl'e statik bağlanır; ortamı `musl.nix`'tir ve
    derleyen makinenin hiçbir başlığı ya da kitaplığı arama yolunda değildir. OpenGL olmaz, sürücüsü çalışırken yüklenir.
    - **Veri dosyaları programın içindedir.** On dört Unicode tablosu, arama haritası ve üç yazı tipi, dört IBM Plex Mono yüzüyle aynı
      tabloda durur (`cmake/TextFiles.cmake`). Onları `ingress_read_file` verir: yolu `embedded:` ile başlayan ve tabloda olan ad
      diskten okunmaz. Okuyan modüller farkı görmez, yeni C yoktur.
      İşlemcisi söylenen (`--march`) program da onları taşır: başka makineye gider, kaynak ağacı orada yoktur.
    - **Giriş yöntemi yoktur** (ibus, fcitx): statik libX11 dil tablolarını derlendiği makinenin klasöründe arar; başka makinede
      Türkçe ve Arapça harflerin hiçbiri yazılamıyordu (denendi). Metni `win/typing` üretir, ölü tuşlar dahil. Öbür X11 programlarında da
      giriş yöntemi açılamayınca bu yol kullanılır; eskiden metin yerelin baytlarıyla geliyordu, UTF-8 değildi.
    - **İş parçacığının yığını 8 MiB diye söylenir** (`threads_posix`): sistemin kendiliğinden verdiği glibc'de `ulimit`'e göre değişir,
      musl'de 128 KiB'dir. Ölçüldü: iç içe 1500 düzeyli notlarda ve 60.000 satırlık belgede ana iş parçacığı 56–68 KiB, işçiler
      12 KiB yığın kullandı.
    - **Kapı** `tools/lint/static_file.py`: yükleyici, dinamik bölüm, glibc etiketi ve kaynak ağacının yolu ikilide olamaz.
      `end_to_end.py` statik programı boş bir kökte, kütüphanesi ve yazı tipi olmayan bir makinede gibi çalıştırır.
  - **Android'in C kitaplığı** (`ANTHRACITE_ANDROID=arm64-v8a|x86_64`, `cmake/Android.cmake`, ortamı `android.nix`): NDK'nin clang'i ve
    bionic ile, Android 8 (API 26) ve sonrası için tek statik dosya. Çekirdek iki yanda da Linux'tur, o yüzden testler telefon
    olmadan burada koşar: x86_64 doğrudan, arm64 `qemu-aarch64` ile. Bu derlemenin penceresi Wayland'inkidir; telefondaki `win_android`'dir (`docs/platform_ve_olay_dongusu.md`).
    - **`char` işaretlidir** (`-fsigned-char`): ARM'da kendiliğinden işaretsizdir.
    - **bionic aynı işi başka çağrılarla yapar**: `rename` → `renameat2(…, 0)`, `unlink` → `unlinkat`, `poll` → `ppoll`.
      `tests/support/trace.py` (`call_of`) ikisini bir sayar. 39 numaralı sinyali program başlamadan kendisi yakalar.
    - **`shm_open` yoktur**: yalnız Wayland penceresi ister, yerine `memfd_create` geçer.
    - **Gerçek telefonda** (ASUS_X018D, Android 8.1, Linux 3.18, 2,7 GB) ekran istemeyen 286 test doğrudan koşturuldu.
      `/tmp` olmadığından öz sınamanın geçici klasörü orada açılamaz (`os_posix/files_selftest.dats`): Android'in dosya yerleriyle
      birlikte çözülecektir. Arena belleğin dörtte biridir, orada 680 MB'dir; dolunca bloklar C kitaplığından gelir.
    - Çağrıları izleyen testler yalnız x86_64'te koşar: QEMU'daki programın çağrıları kendisinin değil, QEMU'nundur.
  - **Windows** (`ANTHRACITE_WINDOW=win32`, `cmake/Windows.cmake`, ortamı `windows.nix`): Linux'ta sarmalanmamış clang ve lld ile
    tek `.exe` derlenir, Wine ile koşar; gcc'nin hiçbir parçası girmez. ATS2'nin C'si `size_t`'yi `long` sayar, Windows'ta o 32
    bittir: iki satırı uyarlanmış bir kopyası kullanılır. Unicode tablolarını üreten programlar aynı derlemenin içinde bu makine
    için derlenir. Program dosyalarını musl'deki gibi içinde taşır.
    - **Yol her yerde `/` iledir.** `\` ile yazılmış yol yalnız sistemin (`os_win`) ve kasa penceresinin (`path_as_written`) girişinde
      çevrilir; sistemin ayar klasörünü `os/path_words` söyler.
    - **Metin** Windows'un çağrılarına yalnız `os_win/wide` ile gider: bozuk UTF-8 ya da içinde 0 olan metin reddedilir. Modül saftır
      ve her sistemde Python'un çevirisiyle, bütün Unicode üzerinde karşılaştırılır.
    - **Günlük satırının kendisi ortaktır** (`os/base/log_line`); sistemin verdiği yalnız kilitli hata akışıdır (`os/log_out`).
    - **Klasör silme tek yerdedir** (`os/tree_removal`): kullanıcının sildiği klasör de öz sınamanınki de onu kullanır.
    - **Kapılar** Windows derlemesini kendi başlıklarıyla denetler (`c_target.txt`); çağrıları `os_calls.toml`'un `[win32]` bölümüdür, orada
      bir POSIX adı ihlaldir (S006).
    - **Kayıt:** Windows'ta bir kayıt, aynı klasörde yazılıp diske indirilen bir dosyanın tek adımda adı almasıdır; iki
      dosyanın yer değiştirmesi `ReplaceFileW` iledir ve yarıda kalan her adımda metin ya eski adındadır ya da günlüğün
      söylediği yerdedir. Notun ilk oluşturma zamanı dosyanın kendi zamanına yazılır ve geri okunur: onu saklamayan yerde (Wine,
      bazı ağ diskleri) zaman kayıttan sonra kaybolur ve günlüğe yazılır, ek özniteliği olmayan Linux dosya sistemindeki gibi.
    - **Klasörün içindekiler** klasörün tutamacından açılır (`NtCreateFile`); bir nottaki bağ yalnız http, https ve mailto
      için sisteme verilir.
    - **Geçersiz ad "yok" demek değildir** (`FaultNoName`): öyle bir dosya olamaz, ama o adla istenen klasör için
      "açılamadı" denir. Fazla uzun ad Linux'ta da böyle okunur.
    - **İşlemcinin karesi** `SetDIBitsToDevice` ile gösterilir; yanında tutulan tek kopya, program çizemezken (açığa çıkan
      alan, sürüklenen kenar) pencereyi doldurur. `CreateDIBSection` + `BitBlt` aynı bellekle Wine'da büyük karelerde iki
      kata yakın sürdü. Öz sınama bu kopyayı çizimden sayar (`plat_frame_bytes`); bellek sınırı her sistemde aynıdır.
    - **Ekran kartıyla çizim Direct3D 11 iledir** (`gfx_dx`, `surf_dx_win32`; toplu çizim ve iç içe kırpma OpenGL ile ortaktır). İki
      tamponlu takas zincirinde gösterilen tamponun içi tanımsız kaldığından her kare önce karta kopyalanır ve pencere yeniden
      istendiğinde o kopya gösterilir; 1100x720'de kare başına 1,3-2,3 ms ölçüldü. Kart yoksa işlemci onun yerini alır (WARP).
      - **Aygıt giderse** (sürücü güncellemesi, kartın sıfırlanması) çizici aynı pencerede yeni bir aygıtla sürer. `rend_present` bunu
        yanıtında söyler (`PresentedAnew`): harfler ve görseller yeniden yüklenir, kare bir kez daha çizilir. Eski aygıtın doku
        adları yenisinde hiçbir şeyi göstermez. Aygıt bulunamazsa program resimsiz sürer, notları kaydeder ve bir sonraki karede,
        en sık saniyede bir, yeniden dener.
      - Her nesne bir `Com(tür)`'dür: yalnız onu yapan çağrı verir, yalnız `com_release` alır; iki kez bırakılan ya da bırakılmayan
        nesne derlenmez.
      - Tam piksel merkezinden geçen yatay kenarı Direct3D bir alt satıra sayar, OpenGL üst satıra. Köşe programı yalnız böyle bir
        kenarı 1/256 piksel indirir; iki çizim aynı satırları kaplar.
      - Wine'ın Direct3D'si OpenGL ile piksel piksel aynıdır. DXVK bir sahnede tek pikselde 3/255 ayrılır (sınır 2/255).
    - **Sınama takımı Wine'da koşar:** her programın yanında onu Wine'da çalıştıran bir başlatıcı üretilir. Linux'un çağrılarını
      durduran ya da bozan betikler (`ANTHRACITE_TESTS_LINUX`) ile çekirdek ve bellek zorlama sınamaları orada kurulmaz.
      Wine her zaman kendi geçici klasöründe koşar (`windows.nix`), kişinin `~/.wine`'ına dokunmaz. Gerçek Windows'ta
      denenene kadar bu sürüm "Wine'da sınandı" diye anılır.
  - **Programın bir dosyanın yanına koyduğu dosyanın adı** iki sistemde de tek saf modüldendir (`os/beside_names`): noktayla başlar, ne
    için olduğunu, özetini ve yanında durduğu dosyanın adını söyler. En çok 255 bayttır, uzun ad harf bölünmeden kısalır. İzleyici
    nokta adlarını zaten geçtiği için ayrı süzgeci yoktur: kullanıcının `.tmp` ile biten dosyası söylenir.
  - **Dalga 1'in sonunda** `src` altındaki `.cats` satırı 1819'dan 599'a, dosyası 18'den 7'ye indi. Kalanlar: çalışma zamanı
    çekirdeğinin ve makine bilgisinin hücreleri, `airlock`, `mem`, `cstr` ve gömülü yazı tipleri.
  - **Linux ve POSIX arka ucunda** karar, döngü ve ayrıştırma ATS'tedir. C'de yalnız ATS'in tutamayacağı şeyler kalır: kapatma
    isteğinin hücreleri, günlük kilidinin hücresi, komut satırının ömür boyu odası, bit alanlı `perf_event_attr` başlatıcısı. Hücreler
    `static` değildir: ikinci bir kopya bağlama hatası verir. Günlük satırı 8192 bayta kadar tek `write` ile çıkar, uzunu kesilmeden
    kilit altında parça parça yazılır. Hiç okunmayan 128 satırlık günlük halkası kalktı.

## 10. Ortaklaştırmada ayrı kalanlar

Benziyor ama birleştirmek zorlama olur; mantıkları ayrıdır.

- **Ad ipucu ile bağlantı önizlemesi zamanlayıcıları:** Durum makineleri farklı. Ortak `due_after` zaten paylaşılıyor.
- **Tekerlek adımları:** Her yüzey farklı sınırlıyor; sınır verisi çağıranda.
- **Önizleme ile editör seçimi (bas/sürükle):** Ortak çekirdek zaten aşağıda paylaşılıyor.
- **Tek satırlık giriş alanları:** Zaten tek `edit_line`.
- **Gömülü seçimin önbellekteki kaydı:** Gömülü belge paylaşılıyor, imleç tutamaz.
- **`caret` ile `click` (visual_query):** Ters işlemler.
- **GSUB ile GPOS aşama uygulama:** Yapı farklı; birleştirmek bayrak yağmuru gerektirir.
- **Biçim içi farklı yürüyüşler:** TrueType ile CFF kontur yürüyüşü, CFF DICT ile charstring sayıları,
  PNG inflate ile JPEG Huffman.
- **Biçim başına okuyucular:** PNG be32 üst sınırı, BMP LE işaretli, JPEG sonu sıfır; anlamları bilerek farklı.
- **Ctrl+ok sözcük gezinmesi ile `word_break`:** Değiştirmek davranış değişikliği olur, tekrar giderme değil.
- **Başsız sütun tabanlı yukarı/aşağı:** Şekillendirme kapalıyken kullanılan yedek yol.
- **Üretilmiş Unicode tabloları:** Veri olarak doğru; arama zaten `PropertyDomain` ile tek.
- **`ui_scroll_bar`:** Çizim zaten tek.
- **Sekme kapatma sabitleri:** 24 (isabet bölgesi), 30 (başlık yeri), 26 (bölme başlığı dolgusu) ayrı kavramlar.
