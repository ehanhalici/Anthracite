# ATS2 geliştirme, formel mimari ve refactoring kuralları

Bu belge proje içi geliştirme rehberidir. Özel değişmezler
[ajan kurallarında](../.agents/rules) ve alt becerilerde
([principal-software-architect](../.agents/skills/principal-software-architect/SKILL.md),
[ats2-rigorous-formal-architect](../.agents/skills/ats2-rigorous-formal-architect/SKILL.md))
tutulur; gerçek uygulama sınırları ilgili alt sistem rehberinden ve `.sats`
sözleşmesinden okunur.

---

## 1. Yazılım Mimarisi Prensipleri (`principal-software-architect`)

### 1.1 Tek Sorumluluk (SRP), Atomiklik ve SLAP

- **Tek Görev Kuralı:** Bir fonksiyon yalnızca tek bir mantıksal işlemden
  sorumludur. Adı `and`/`or`/`then` içeren veya doğrulama, iş mantığı ve
  G/Ç/loglamayı tek gövdede birleştiren fonksiyonlar yasaktır.
- **Mantıklı Alt Parçalar:** Her iş mantıklı alt parçalara ayrılır; bir fonksiyon
  tek bir işi yapar. Satır sayısı ölçüt değildir; ayrılabilir işler yardımcı
  fonksiyonlara çıkarılır.
- **Tek Soyutlama Seviyesi (SLAP):** Yüksek seviyeli orkestrasyon fonksiyonları
  doğrudan bit kaydırma, ofset aritmetiği, ham tampon indeksleme veya C FFI
  ayrıntılarıyla ilgilenemez; alt yordamlara delege eder.
- **Bayrak Parametresi Yasağı (Flag Arguments):** `boolean` bayrak alıp içeride
  `if flag` dallanması yapan fonksiyonlar yerine `Toggle` veya iki ayrı işlev
  (`caret_move_left` / `caret_move_right`) tanımlanır.

### 1.2 Tip Güvenliği, FSM, Saf Çekirdek ve Sözleşmeler

- **Sıfır Ham String / Magic Int Durumu:** Durumlar, roller, olaylar ve komutlar
  ham `string` veya çıplak `int` yerine `datatype`, `sortdef`, `Toggle` veya
  açık durum matrisleriyle modellenir. (`CHAR_*`, uzunluk/piksel, `NF_*`
  ofsetleri ve C sabitleri sahte `datatype` yapılmaz.)
- **Parse, Don't Validate & Sınır Hava Kilidi:** Dış dünyadan (C ABI, JSON, OS,
  kullanıcı girdisi) gelen veriler sistem sınırında (`airlock_*` ve ayrıştırıcı
  kapılarında) doğrulanıp tiplenmiş yapıya dönüştürülür; iç çekirdekte tekrar
  tekrar null/aralık kontrolüne gerek kalmaz.
- **Akış Kontrolü & Kapsamlı `case+` (No Wildcards):** Derin `if-else`
  piramitleri (derinlik > 2) yerine erken çıkış (guard clauses), geçiş
  tabloları ve `| _ =>` jokeri olmayan tam kapsamlı `case+` kullanılır.
- **Çekirdek ve Kabuk Ayrımı:** Hesaplama/dönüşüm mantığı yan etkisiz saf
  fonksiyonlarda toplanır; G/Ç ve yan etkiler dış çeperde izole edilir.
  Değişkenler varsayılan olarak değişmezdir (`val`).
- **Hata Yönetimi ve Sözleşmeler:** Sessiz hata yutma ve sahte varsayılan değer
  döndürme yasaktır. Kurtarılabilir hatalar `Option_vt` / `@(bool, T)` veya açık
  sonuç tipleriyle (`FontSpanRead`, `NativeAnalysisRead`) taşınır; kutulu `Option`
  kullanılmaz.
- **Veri Odaklı Tasarım & Mekanik Sempati:** SoA yerleşimi, ardışık bellek,
  sıfır-kopya dilimler (`!Buf`, `string`) ve $O(L+N)$ monotonik imleç geçişleri
  korunur.
- **Kapsamlı Yaşam Döngüsü, RAII ve Atomik Kalıcılık:** Doğrusal tipler (`Buf`,
  `DocOf` (dışarıda `Doc = [n,t] DocOf(n,t)`), `Font`, `Image`, `Rend`, `Plat`, `App`) tam olarak bir kez serbest
  bırakılır. Kritik dosya yazımları geçici `.tmp` + `fsync` + atomik `rename`
  (`write_file`, `src/os/files.sats`) üzerinden yapılır.
- **Yapılandırılmış Gözlemlenebilirlik:** Günlük çıktıları anahtar-değer
  (`event=... status=...`) veya yapılandırılmış `[BİLEŞEN]` biçiminde üretilir.

---

## 2. ATS2 Formel Mimari ve Güvenlik Sınırı (`ats2-rigorous-formal-architect`)

### 2.1 Tabu ve İkame Matrisi

| Katman | Yasak (Tabu) | Zorunlu İkame |
| --- | --- | --- |
| **FFI & Tip Dönüşümü** | `$UNSAFE.cast`, denetlenmeyen `castfn`, `g1ofg0`/`g0ofg1` | `prfn`/`prfun` yapıcı lemmalar ve `airlock_*` kapıları |
| **Opak Sahipler** | 11. bir `assume` eklemek | Yalnızca 10 onaylı sahip (`ats_purity.toml [assume]`, `cmake/SourceIntegrity.cmake`): `Buf`, `BufN`, `DocOf`, `Font`, `Image`, `Rend`, `Plat`, `App`, `Ingress`, `WorkerIngress` |
| **Bellek Erişimi** | Ham `ptr` okuması/yazması, algoritmik `buf_ptr` | İndekslenmiş `ptr(l)` + doğrusal görünüm (`view`) veya `Buf` sözleşmesi |
| **Özyineleme** | Metriksiz `fun` veya yakıtla sonlanan özyineleme | Her özyinelemede gerçek sonlanma metriği (`.<n>.`); boyut sınırı veya iş bütçesi gerekiyorsa adı ve gerekçesi olan bir sabit (`GLYPH_WORK_BUDGET`, `CAS_RETRY_LIMIT`); düşmanca girdinin iş bütçesi `foundation/budget.sats` (`Budget(n)`) |
| **Örüntü Eşleme** | `case-`, `case`, `| _ =>` joker dalı | Tam kapsamlı `case+` (exhaustive pattern matching) |
| **Algoritmik C** | `.cats`/`.h` içinde döngü veya algoritma, üretimde C JPEG | Saf ATS2; C tarafında yalnız OS/X11/GL sınır adaptörleri |
| **Kurtarılabilir Hata** | Çizim/yerleşim/analiz reddedildiğinde `anth_die_*` ile core dump almak | `FontSpanRejected` / `NativeAnalysisRejected` için güvenli fallback |

### 2.2 Sınır Hava Kilidi ve Çökme Koruması

- ATS üretimi önce `patsopt -tc`, sonra C üretimi üzerinden geçer.
- Dış tamsayılar `airlock_pos` ve `airlock_i32` kapılarından geçer (`airlock_nat` silindi;
  ad geri gelirse ATS018 reddeder).
  Çalışma zamanı indeks denetimi kapısı yoktur (`airlock_below`, `airlock_word`,
  `airlock_span`, `bufn_index`, `slot_check` silindi; ATS016 bunları yasaklar):
  her indeks tiple kanıtlanır ya da dış veri bir kez `node_ix`/`text_ix` gibi
  `Option` döndüren bir ayrıştırıcıdan geçer.
- **Hava Kilidi Ön Koşul Koruması:** `airlock_pos` ve `airlock_i32` sözleşme ihlalinde
  `abort()` çağırarak süreci durdurur. Bu nedenle:
  1. Doğal sayı gereken bir değer çalışma zamanında daraltılmaz: indeks baştan taşınır
     ya da dış değer `Option` döndüren bir ayrıştırıcıdan (`node_ix`, `text_ix`) geçer;
     bir uzunluk farkı (`b - a`) ancak `a <= b` dalında hesaplanır, dal koşulu tipte kanıt olur.
  2. Özyineleme yakıtı yoktur: her döngü gerçek bir metrikle iner. Olay kuyruğu
     parti sınırı (`EVENT_DRAIN_BATCH_LIMIT = 64`), ikili arama adım sınırı veya
     metin uzunluğu gibi doğal sayaçlar sıfıra indiğinde `abort()` atmadan
     normal döner; düşmanca girdiye karşı iş bütçeleri açık bir ret döndürür. İş bütçesinin
     tek yeri `foundation/budget.sats`'tır: `Budget(n)` kutusuz, kapanışsız tek bir `int`
     (düz kayıt) ve yürüyüşün sonlanma metriğidir (`.<n>.`). `budget_spend` tipte `n > 0` ister;
     yürüyüş önce `budget_check` sorar (`BudgetLeft`: `n > 0`, `BudgetExhausted`: `n = 0`) ve
     tükenmeyi kendi tipli ret sebebine çevirir, eriştiği "o anki değeri" döndürmez. Şablonlardır:
     birim `staload "foundation/budget.sats"` ve `staload _ = "foundation/budget.dats"` yazar.
     Testler: `budget_contracts`, `budget_{zero,unchecked}_type_error`.
- **Kurtarılabilir Metin / Yerleşim Reddi:** `visual_wrap.dats`, `visual_plan.dats`
  ve `font_text_boundaries.dats` gibi arayüz/yerleşim modülleri, geçersiz veya
  parçalı UTF-8 / CR-LF / paragraf ayırıcı girişlerinde süreci sonlandırmak
  yerine doğrusal kaynağı güvenle tüketip yedek ölçüme düşer.
- JPEG algoritması ATS2 içindedir; [C stb](../vendor/stb/README.md) yalnız test
  orakılıdır, üretim yedeği değildir.

### 2.3 Saflık Kapısı (`tools/lint/ats_purity.py`)

Bu bölümdeki yasaklar makineyle denetlenir. `.githooks/pre-commit`, index
anlık görüntüsünü (`--staged`) denetler; CTest `ats_purity` testi aynı denetimi
çalışma ağacında (`--all`) koşar. Kurulum: `git config core.hooksPath .githooks`.
Kurallar yorumları, dizeleri ve karakter sabitlerini yok sayar:

| Kimlik | Yasak |
| --- | --- |
| ATS001 | `$UNSAFE`, `$UN`, `unsafe.sats` |
| ATS002 | `castfn`, `praxi`, `castvwtp*`, `$solver_assert`, kanıtı (`primplement`) olmayan `prfun` |
| ATS003 | Onaylı sahipler (`ats_purity.toml [assume]`) dışında `assume`; her biri tam bir kez ve belirlenen dosyada |
| ATS004 | `g1ofg0`/`g0ofg1`, hiçbir dosyada (`[airlock] files` boş; yerine `airlock_int` / `airlock_int0` / `airlock_string`) |
| ATS005 | `case`, `case-`, `val-`, `+` olmadan kurucu bağlama, `$showtype` |
| ATS006 | Datatype üzerinde `\| _ =>`, değişken veya `(_, _)` jokeri; yalnız tüm dalları int/char sabiti olan eşlemede izinli |
| ATS007 | Boundary dosyaları dışında `%{ %}`; kernel kök hücre birimlerinde yalnız `#include`, `#define X 1`, `ANTH_*()` |
| ATS008 | Boundary dışında `mac#`/`ext#`/`sta#` C içe aktarımı; `anth_die_*` yalnız `airlock.sats`'ta |
| ATS009 | `extern val/var`, `$extfcall`, `$effmask*`, `$vcopyenv*`, istisnalar, `while`/`for`, ham `ptr0_get/set`; boundary dışında `$extval`/`$extype` |
| ATS010 | Bir döngüdeki (`fun`/`and` grubu) özyinelemede `.<…>.` metriğinin olmaması |
| ATS011 | Listede olmayan C dosyası; döngüsüz boundary C'de döngü; dondurulmuş legacy C'nin döngü sayısının büyümesi |
| ATS012 | Payload'lı nonlinear `datatype` (her kurucu GC'siz bir kutu sızdırır); `of ()` nullary sayılır |
| ATS013 | Sahip modüller dışında `mem_i32`, `ptr_string` gibi ham C bellek erişimi |
| ATS014 | Kuyruk olmayan özyineleme (yığın büyür) yasak; tek istisna `[[bounded_recursion]]` listesi: derinliği girdiden bağımsız küçük bir statik sabitle sınırlı ağaç özyinelemeleri (dosya, adlar, sınır, gerekçe). Doğrusal yürüyüşler biriktirici, yerinde `&T >> _` + `fold@` ya da sabit arena kullanır. Liste: `ats_purity.py --list-non-tail`. `val r = f(xs) prval () = fold@(l) in r end` ve `a andalso f(x)` kuyruk sayılır |
| ATS015 | Dosya başına dondurulmuş sayının üstünde dinamik `Buf` ofseti (`buf_get`/`buf_set`/`buf_get32`...); yeni kod `BufN` + `bufn_*` kullanır; erişim başına denetimi yalnızca yeniden adlandıran sarmalayıcılar (`bv_*`, `field_*`) da dinamik ofset sayılır |
| ATS016 | Çalışma zamanı indeks denetimi kapıları (`airlock_below`/`airlock_word`/`airlock_span`/`bufn_index`/`slot_check`) silindi; ad geri gelirse kapı reddeder (dondurulmuş sayı her dosyada 0). Dış indeks bir kez `Option` döndüren bir ayrıştırıcıdan geçer, ardından kanıtlı erişim |
| ATS017 | `airlock_nat(imax(0, …))` sessiz kırpma (dosya bazlı ratchet; her dosyada 0, `airlock_nat` silindi): değer ya statik indeksle taşınır ya da bir kez ayrıştırılıp görünür şekilde reddedilir |
| ATS018 | `airlock_nat` (negatifte abort): bildirimi ve C makrosu silindi, dondurulmuş sayı her dosyada 0; ad geri gelirse kapı reddeder. İndeks baştan taşınır veya dış değer `Option` döndüren ayrıştırıcıdan geçer |
| ATS019 | Gerekçe yorumu olmayan `seen_*` (ratchet): başarı/başarısızlık bildiren sonuç atılamaz; anlamsız değer atılıyorsa aynı ya da önceki satırda neden yazılır |
| ATS020 | Açık `.sats` yüzünde belgesi `~1` diyen ama dönüş tipi aralıksız `int` olan fonksiyon (ratchet, hedef 0): aralık tipte yazılır (`[r:int \| r >= ~1 …]`) ya da `Option`/datatype döner |
| ATS021 | Gerekçesiz `imax(0, …)` kırpması (dosya bazlı ratchet, `src/` hedefi 0): değer indeksli taşınır, gizli değişmezse `airlock_int` + test ile görünür ret olur; meşru geometri/pencere sınırıysa aynı ya da önceki satırda `(* clamp: neden *)` gerekçesi taşır |
| ATS022 | Açık `.sats` yüzünde çıplak `int` dönen fonksiyon (dosya bazlı ratchet, yalnızca azalır): sayı/ofset `[n:nat] int(n)`, nöbetçi aralık tipi; doğası gereği işaretli ya da okumada kanıtlanamayan değer kendi modülünün aralık tipini ya da `I32` döner (`foundation/int_kinds.sats` kalktı). `= "mac#…"`/`"ext#…"` C sınırı sayılmaz |
| ATS037 | `src/mem_array.hats` ve `src/mem.dats` dışında prelude'un `arrayptr_*` ayırma/bırakma çağrıları (tipli dizi `mem_array_*` ile yapılır) |
| ATS023 | `ingress_open` (dış dünya yetkisi) yalnızca `src/program.dats` içinde ve tam bir kez açılır; bir worker iş parçacığının kendi yetkisi `ingress_worker_open` yalnızca iş parçacığının girişinde (`src/ui_workspace/workers/worker_context.dats`) bir kez açılır; testler kendi düzeneklerini kurduğu için muaftır |

İstisnalar ve boundary listeleri yalnız `tools/lint/ats_purity.toml` içindedir.

**Modül başına sayaçlar (ATS024–ATS034, ATS036, ATS038, ATS039).** Yalnız `src/` sayılır (yorum ve dizeler
boş); sayı modül başına (`ats_modules.module_of`: dizin, `private/`'ta kesilir) toplanır ve
`ats_purity.toml`'da bugünkü değerinde dondurulur. Sayı tablonun üstündeyse kapı reddeder;
altındaysa da tablo indirilene kadar reddeder, yani tablo hep ağaca eşittir ve yalnız iner.
Sıfıra inen modül tablodan çıkar; desen o modüle bir daha giremez. Tablo dökümü:
`ats_purity.py --freeze TABLO`. Çekirdek "saf" demek etki bölgesi dışı demektir (kabuk:
`src` kökü, `core_runtime`, `ui_workspace/application`, `ui_workspace/workers`; yetki
sahipleri: `ingress`, `os`, `win`, bunların arka uçları, `gfx_gpu`, `gfx_gl`).

| Kimlik | Tablo | Sayılan |
| --- | --- | --- |
| ATS024 | `pure_effect_calls` | Saf çekirdekte etki çağrısı: `println!`/`print!`/`prerr*`/`fprint*`, `log_*`, `diag_*`, `report_failure*`, `performance_*`, `gl*`, `ingress_reject*` |
| ATS025 | `airlock_int_calls` | `airlock_int`/`airlock_int0`/`airlock_pos`/`airlock_i32` (tip unutulup çalışma zamanında geri alınıyor); `src/airlock.*` hariç |
| ATS026 | `checked_narrowing` | `checked_nat`/`_upto`/`_between`/`_flag`/`_or_neg1` ve kutu ayıran `nat_ix` |
| ATS027 | `untyped_local_sentinels` | Düz `int` tipli fonksiyondan dönen ya da düz `int` `var`'da tutulan `~1` nöbetçisi |
| ATS028 | `found_records` | İndekssiz değerin yanında `found`/`ok` `bool` alanlı kayıt ve "yok" değeri (`@{found=false…}`, `@(false, 0)`) |
| ATS029 | `flag_params` | Davranış seçen `bool` parametre (`if flag then` / `case+ flag of`): tipi tanımın kendi başlığında ya da `.sats`/`extern fun` bildiriminde, dallanma `implement` gövdesinde (bildirim başına bir kez, bildiren modülde) |
| ATS030 | `fuel_functions` | Gerçek ölçü yerine yakıt parametresi ya da yakıt metriği |
| ATS031 | `capacity_branches` | `if` koşulunda `bufn_capacity`/`buf_cap` ve `buf_set_len_checked` |
| ATS032 | `plain_arith_calls` | İndeks düşüren `iadd`/`isub`/`imul`/`idiv`/`imod` |
| ATS033 | `int_kind_uses` | kalkan `foundation/int_kinds.sats`'taki gibi düz `int` takma adlarının kullanımı (tablo boş; dosya geri gelirse sayar) |
| ATS034 | `range_copies` | Aralığı C içinde denetlenen kopyalar: `buf_append_at`/`buf_copy_range`/`buf_move_within`/`buf_copy_to_ptr` |
| ATS036 | `ignored_signals` | Gerekçesiz `val _ =`/`ignoret`, çalışma zamanı abort/daraltma çağrısı (`nat_ix`, `assert*`, `abort`, `exit`, `*_die`…), sabite eşlenen hata kurucusu (`XRejected => 0`); `src/airlock.*` hariç |
| ATS038 | `unannotated_effects` | Saf çekirdekte etki açıklaması olmayan `fun`/`fn` bildirimi (tablo boş) |
| ATS039 | `plain_int_decls` | Bildirilen türlerde düz `int` ya da `I32`: parametre, dönüş, kayıt alanı, kurucu argümanı; C bağlamaları ve `src/airlock.*` hariç. Yerler: `--list-plain-int YOL` |

**Etki açıklamaları (`:<>`).** Saf çekirdeğin fonksiyonları `:<>` ya da etkilerini adıyla
(`:<!wrt>` ...) taşır; ATS038 açıklamasız bildirimi reddeder. Derleyici zorlar: `:<>` bir fonksiyon
açıklamasız ya da etkili bir fonksiyonu çağırırsa `some disallowed effects may be incurred`
hatası verir. `airlock_int` (kimlik, denetimsiz) de `:<>`'dir. `foundation/checked_ix.hats`'ta
ham `int`'i okuyan `int_word` `:<>`, aralık dışı değeri günlüğe yazan `int_range_rejected` `:<1>`'dir.

**ATS035 (tablo büyümesi, yalnız `--staged`):** `ats_purity.toml` ve `ingress.toml`'un
index kopyası HEAD ile karşılaştırılır; yeni girdi, yeni liste elemanı, büyüyen sayı ya da
değişen değer büyümedir (yalnız `reason`/`bound` serbest metni değişebilir). Yeni bir
sayaç tablosu yalnız kural koduyla aynı commit'te (HEAD'in toml'u ve aracı adı bilmez,
staged araç bilir) ve staged ağacın gerçek sayımına satır satır eşit doğar; ondan sonra
yalnız küçülür. Tablo indirmek serbesttir. Var olan bir sayaç tablosu yalnız kendi kuralının
kodu düzeltilince yeniden dondurulur (büyüyebilir): `ats_purity.py` HEAD'den farklı, commit'te
hiçbir ATS kaynağı (`.sats`/`.dats`/`.hats`) değişmiyor ve tablo staged ağacın gerçek sayımına
satır satır eşit. Ağaç HEAD'inkiyle aynı olduğundan fazlalık yalnız yeni kuralın gördüğü eski
yerlerdir; kodu değişmeyen kuralın tablosu kıpırdayamaz. İstisna listeleri, `ingress.toml` ve
`c_arith.toml` bu yolla büyümez.
**Taşınma:** C sınırı listeleri (`[boundary]`, `[c_sources]`, `[legacy_c_loops]`) bölünen ya da adı
değişen dosyayı izler. Yeni ad ancak şu üç koşulla girer: listeden bir dosya aynı commit'te ağaçtan
kalkmıştır; yeni ad HEAD'de olmayan bir dosyadır; sınırın bütünü büyümemiştir, yani C gövde satırı,
C döngüsü ve C'ye bağlanan ad sayılarının hiçbiri artmamıştır (`#include`, koşul ve boş koruyucu
satırları sayılmaz).
**Yeni arka uç** (kullanıcı onayı 2026-12-24): C sınırı olmayan bir arka uç dizini (`ats_modules.py` `BACKENDS`) ilk sınır
dosyalarını tek commit'te alır. Her biri şu üç koşulu sağlar: HEAD'de olmayan bir `.sats`'tır ve dizinin HEAD'de sınır dosyası
yoktur; içinde C yoktur (C bloğu yalnız `#include`, `$extval` yalnız tek bir ad, `$extype` yalnız bir tür); bağladığı her
işlevin `os_calls.toml`'da satırı vardır ve o dizinde kullanılabilir. Dizinin sınırı bir kez kurulur, sonraki bağlamalar var
olan dosyalara girer.
Muafiyet listeleri büyümez: sonlanmayan döngü (`[[nonterminating]]`), sınırlı özyineleme
(`[[bounded_recursion]]`) ve Ingress (`tools/lint/ingress.toml`) listelerine satır eklenmez.
Tek istisna ters yöndedir (kullanıcı onayı 2026-12-31): Java kitaplıktaki işlevi adıyla aradığı için `src/win_android` içindeki
sınır dosyası `ext#Java_org_anthracite_Native_<ad>` yazabilir; gövdesi ATS'tedir.

**Ingress duvarı** (`src/ingress/`, modül kuralları M005/M006/M008, ATS023): dış dünyaya
(dosya sistemi, X11 olayları, pano, ortam, argümanlar, saat, fontconfig) yalnızca
`src/ingress/` dokunur ve her işlemi doğrusal `Ingress` yetkisini (`absview`,
derlemede silinir) ister. Yetkiyi yalnızca kabuk tutar (`src/program.dats` açar;
`core_runtime`, `ui_workspace/application`, `ui_workspace/workers` aşağı geçirir).
İspatlı çekirdek yetkiyi göremez (M006): dış girdiyi ancak ingress'in kanıtlı tipe
çevirdiği değer ya da görünür bir `Rejected` olarak alır. Geçersiz girdi
`event=ingress ... status=rejected fallback=<ad>` logu yazar; yedek davranışın adı vardır.
X11 olayı `ingress_next_event` içinde bir kez çözülür (`Event`: EvKey/EvText/EvButton/
EvMotion/EvWheel/EvResize/EvPaste/...; aralık dışı alan `EvRejected`, döngü atar); UI
ham olayı görmez, yalnız `win/input.sats` tiplerini (KeyPress, Pointer, Spot,
Mods, Btn) okur. Ham olay okumaları (`plat_next`, `plat_reply`, `plat_read`) ham yüz
`win/win_events.sats`'tadır; yalnız ingress içe alır.
Süreç girdileri de kapıdan girer: argv bir kez `ingress_args` ile `RunMode`'a
(RunNormal/RunSelfTest/RunFoldDump) ayrışır; ortam `ingress_env` ile `EnvRead`
(EnvSet/EnvEmpty/EnvUnset) olarak okunur, anahtar ve yol değişkenleri
(`ingress_env_switch`, `ingress_env_path`) kullanılamaz değerde `env.<ad>` reddi ve adlı
yedek alır; izleme bayrakları kabukta bir kez okunup çekirdeğe tipli değer olarak iner.
Worker havuzu ortamı da kabuktan gelir: çekirdek (`kernel/workers.dats`) `getenv` çağırmaz;
`worker_config_read(pf | )` (`core_runtime/worker_config.sats`) `ANTHRACITE_WORKERS` (aralık tipli
0..32 sayı ya da otomatik), `_THREAD_JITTER`, `_WORKER_COUNTERS`, `_PARALLEL_WRAP`,
`_PARALLEL_SEARCH` (bool) değişkenlerini bir kez okur, `program.dats` sonucu `workers_configure`
ile verir. Tanımsız: adlı varsayılan, log yok; boş/bozuk: `env.<ad>` reddi + adlı yedek
(`workers_auto`, `workers_limit`, `thread_jitter_off`, `worker_counters_off`, `parallel_wrap_on`,
`parallel_search_off`). Havuz boyutu/jitter/sayaç yalnız havuz başlamadan etkilidir; wrap/search
anahtarları `workers_set_wrap/_search` ile her an değişir (testler `setenv` yerine bunu kullanır).
Arena ortamı da kabuktan gelir: çekirdek (`kernel/arena.dats`) `getenv` çağırmaz; arena ya
`arena_configure(ArenaConfig)` ile (`enabled`, `reserve_cap`, `prefault`; açılış hakkını kazanırsa
`true`) ya da ilk ayırmada `arena_config_default()` ile tembel açılır. `program.dats`
`ingress_open`'dan hemen sonra, ilk ATS ayırmasından önce `arena_config_apply(arena_config_read(pf | ))`
(`core_runtime/arena_config.sats`) çağırır: `ANTHRACITE_ARENA` ve `_ARENA_NO_PREFAULT` anahtardır
(`1`/`0`; `NO_PREFAULT=0` ön doldurmayı açık tutar), `_ARENA_MAX` bayt sayısıdır
(`ingress_env_bytes`). Bu okuyucular (`ingress_env_switch`, `ingress_env_bytes`) kutu ayırmaz;
ayırma arenayı varsayılanlarla açardı. Boş/bozuk: `env.<ad>` reddi + adlı yedek (`arena_on`,
`arena_prefault_on`, `arena_reserve_auto`; ilk commit'in, 100 MiB, altı `arena_reserve_auto`,
64 GiB üstü `arena_reserve_limit`). Arena açıldıktan sonra gelen yapılandırma kullanılmaz:
`event=arena_config status=rejected reason=already_started fallback=arena_defaults`.
`program.dats`'ı bağlamayan test/araç yürütücülerinde bu değişkenler etkisizdir (arena
varsayılanlarla açılır); gerekiyorsa aynı yolu çağırır (`arena_config_contracts`).
Saat `ingress_now` ile `Instant` (nat ns, `foundation/instant.sats`) olarak okunur;
çekirdek saati okumaz: olayın/karenin `Instant`'ını alır. Kare bekletmemesi gereken işler
(arka plan sarma, embed işi) zaman bütçesi değil iş kotası (`WorkQuota`: satır, izin) alır;
kotayı kabuk her çizim geçişinde `ingress_tick` ile ölçtüğü süreden öğrendiği birim
maliyete göre verir (`application/work_rate`), çekirdek harcadığını geri söyler. Profil
evre sayaçları (`performance_mark()` / `performance_mark_end(evre, t0)`, `PerfMark`) saati
perf katmanının içinde okur (profil kapalıyken ya da ana iş parçacığı dışında okumaz, 0);
çekirdekteki evre noktaları (render, font, layout, `AST_REPARSE`) saat taşımaz. Tek
örnek kilidi `InstanceLock` (sahip pid'i `Option_vt(Nat)`), fontconfig `FontPathRead`
döner.
Ham yüzleri (`os/files.sats`, `os/process.sats`, `os/desktop.sats`, `os/instance_lock.sats`,
`os/change_watch.sats`, `os/file_stamp.sats`, `os/vault_path.sats`, `os/stop_signal.sats`,
`win/win_events.sats`) içe alan ve henüz
taşınmamış dosyalar
`tools/lint/ingress.toml` tablosundadır; tablo yalnızca küçülür (artık boştur).
Kabuk yüzleri `os/diag.sats` (günlük yazma) ve `os/selftest_fixture.sats` (selftest
fixture dizini) ham yüz değildir; M008 onları kabuğa ve adı yazılı etki dosyalarına
kapatır. Bugün dışarıda kalan tek dosya (`ui_workspace/common/ui_common.dats`) dondurulmuş
tablodadır; uygulamanın kendi satırlarını `core_runtime/workspace_log` basar. Olay beklemek ve saymak `Ingress` ister (`ingress_wait`, `ingress_pending`).
Saf C dize/sayı yardımcıları (`c_strlen_size` ve onu sınayıp `StrlenFits`/`StrlenTooLong` veren `strlen_of`, `cstr_is_empty`, `cstr_same`, `cstr_byte` (yalnız sabit sayıda okuma; dize boyunca yürüyen döngü `string(n)` üzerinde `str_byte` ile okur),
`c_str_ptr`, `n_i2d`, `n_d2i`, `n_floor`) dış dünya değildir; `os/cstr.sats`
yüzündedir ve M005 dışındadır.

**Etki istekleri** (Faz 6, `src/effect/need.sats`; efekt-işleyici yapısı): çekirdek
okumaz, yazmaz, beklemez. Dışarıya ihtiyacı olan adım tipli bir istek döner:
`Need(k)` (`NeedNote`, `NeedFile`, `NeedHead`, `NeedStat`, `NeedStamp`,
`NeedSourceStamp`, `NeedNoteState`, `NeedDir`, `NeedWrite`, `NeedOp`, `NeedPause`,
`NeedResolve`, `NeedMedia`). Kabuk isteği `ingress_answer(pf | need)` ile kapıdan
yerine getirir ve aynı türden `Answer(k)`'yı (`AnswerNote of NoteRead`,
`AnswerFile of FileRead`, `AnswerStat of StatRead`, `AnswerDir of DirRead` ...)
çekirdeğin devam fonksiyonuna verir. `k` türü isteği yanıta bağlar: `Answer(nk_note)`
bekleyen bir devam yalnız `NeedNote`'un yanıtını alabilir (tip denetimi zorlar).
- Yüz saftır: tipler, istek kurucuları (`need_path`, `need_path_of`) ve yanıt
  serbest bırakma; çekirdek içe alabilir. `IngressError`, `ingress_reject`,
  `FileRead`/`NoteRead`/`StatRead`/`DirRead` de buradadır; `ingress.sats` (yalnız
  kabuk, M006) bu yüzü içe alır.
- Adım biçimi: tek istekli iş `X_need(...) : Need(k)` + `X_answer(..., Answer(k))`
  çiftidir; çok adımlı iş, modülünün kendi devam tipiyle
  `step(state, answer) → Done(sonuç) | Ask(Need(k), state)` döner (ör. arama
  dizininin kasa yürüyüşü: dizin listesi → dosya damgaları → alt dizin).
- Toplu istek: aynı türden istekler `Needs(k, n)` olarak birlikte istenir,
  yanıtlar `Answers(k, n)` aynı sırayla döner (`ingress_answer_all`); çekirdek istek
  başına değil toplu iş başına bir kez yeniden girer (O(n²) yeniden giriş yok).
- Worker: her worker iş parçacığı kendi `WorkerIngress` yetkisini girişinde bir kez
  açar (`ingress_worker_open`, yalnız `ui_workspace/workers/worker_context.dats`,
  ATS023) ve `WorkerContext` içinde tutar; işin kabuğu (`worker_jobs.dats`) çekirdek
  işin isteklerini aynı yorumlayıcıyla yanıtlar (`ingress_worker_answer`). Arama işi
  dosya dosya ilerler (`SearchRun(r)`, r kalan dosya): kaynak damgası
  (`NeedSourceStamp`) → worker önbelleği ya da kaynak (`NeedSourceFile`) → eşleme.
  Damga, dizin ve kaynak yanıtları isteğin yolunu geri verir (`answer_*_at`): yürüyüş
  yolu kopyalamaz (ayırma bütçesi korunur).
- Yorumlayıcı (`src/ingress/ingress_need.dats`) her isteği çekirdeğin eskiden yaptığı
  gibi yapar: okumanın isteğe taşınması davranış değiştirmez. Kaydedilmemiş kopyanın
  `/dev/shm/anthracite` klasörünü yalnız yazan istek yapar; kopyanın kaydı `save_ok` yazmaz.
- Renderer (kare başına yanıt hafızası): renderer (`src/ui_workspace/render`, `embed`)
  çizerken okumaz; `tools/lint/ingress.toml` tablosu boştur. Okuması gereken yer
  `Cache`'in `memo` alanındaki yanıt hafızasına bakar (`memo_stamp`, `memo_stat`,
  `memo_sniff`, `memo_resolve`, `memo_media`, `memo_take_note`, `memo_take_file`;
  `render_memo.hats`): yanıt varsa kullanır; yoksa isteği (`MemoKey`: tür, yol, bağlantı,
  sınır) kaydeder ve "yok" okur (damga yok, medya yok, gömme yüklenmedi). Anahtarlar
  `Need(k)` isteklerinin biçimidir: damga `NeedSourceStamp`, gömülü not `NeedNote`, resim
  baytları `NeedFile`, uzantısız sekme `NeedHead`, dosya var mı `NeedStat`, bağlantı çözümü
  `NeedResolve`, medya klasörleri `NeedMedia`. Gömme kaynak damgası `SourceStamp`'tır
  (`EmbedSourceStamp`). Not ve resim baytları bir kez alınır (`memo_take_*`); diğer yanıtlar
  kareler arası tutulur.
- Kabuk (`ui_workspace/application/render_effects.dats`, `app_draw`): kareden önce
  `frame_answers`, dosyalara yalnız bir izleyici değişiklik bildirdiyse, izleyicilerden biri her
  değişikliği bildiremiyorsa (`ingress_watch_complete`) ya da hafıza `ANSWER_MEMO_LIMIT`'i aştıysa
  yeniden sorar (`render_refresh_changed`, `render_refresh`: son yenilemeden beri bakılan kayıt
  `ingress_answer` ile sorulur, bakılmayan düşer); öbür kareler eldeki yanıtlarla çizilir;
  kare istek kaydettiyse `render_settle` yanıtlar ve kare `rend_begin`'den yeniden çizilir
  (en çok `FRAME_SETTLE_PASSES` geçiş; her geçiş bir zincir adımı çözer: bağlantı, dosya var
  mı, damga, not, iç içe gömme; artan istek sonraki karede sürer: `cache_work_mark_pending`).
  Olaydan sonra `render_answer` kalan istekleri yanıtlar; gömme tıklaması bağlantısı
  çözümsüzse yanıtlanır ve bir kez daha sorulur. Yanıtsız bir istek varken çizilen kare
  ekranda kalmaz: yalnız ilk geçiştir (soğuk başlangıç, değişen dosya, yeni gömme).
  Çizim yan etkisi tek seferlik olanlar (`doc_take_jump`) yanıtsız istek varken
  tüketilmez, sonraki geçişe kalır. Yanıtsız istek "ölçülmedi" demektir (gömme/resim
  yüksekliği önceki değerini korur, "bulunamadı" kutusu çizilmez). Rendereri doğrudan süren
  düzenekler (kabuk selftest'leri, `tests/support/test_frame.hats`) kabuğun rolünü
  `render_prepare` / `render_refresh` / `render_settle` ile oynar.

**Paranoyak denetçi** (`tools/lint/ats_paranoid.py`, birim testleri
`ats_paranoid_rules`): kapının tersine hiçbir şeyi affetmez. Kapının bütün
kurallarını izin listeleri, sınır dosyaları ve ratchet'ler boşaltılarak çalıştırır
(PX00). Üstüne kanıtın kapsamadığı her yeri satır satır bildiren PX01–PX45
kurallarını ekler: kırpma, çalışma zamanı daraltması, atılan sonuç, sessiz
varsayılan, düz int, taşma, sıfıra bölme, ham işaretçi, C, atlanan test, denetim
aracı değişikliği, ingress dışından ham yüz ithali, sıcak modülde değerle geçen
büyük kayıt. İzinli ya da gerekçeli yerler de raporlanır; yanlarında
`{izinli}`, `{gerekçeli}`, `{sınır}`, `{listede}`, `{test}` etiketi yazar. Yanlış
alarm beklenir, ayıklamak insanın işidir.

- Pre-commit hook'u `--staged` ile çalışır. Değişen satırlardaki alarmları ve
  dosya bazında HEAD'e göre artan sayıları (PX39) gösterir. Commit'i durdurmaz;
  `ANTHRACITE_PARANOID_STRICT=1` ile durdurur.
- Tam döküm: `ats_paranoid.py --all` ya da `ats_paranoid.py src --min YÜKSEK`.
- Bir kuralın açıklaması: `--explain PX14`.
`tools/lint/c_bindings.py` (CTest `c_bindings`), her `mac#`/`ext#`/`sta#`
bağlamasını clang AST'sindeki gerçek C bildirimiyle karşılaştırır. Şunlar hata
sayılır: çözülemeyen sembol, parametre sayısı, tip sınıfı veya tamsayı genişliği
farkı, izin listesinde (`[[c_macro_bindings]]`) olmayan makro bağlaması. Aynı
genişlikte işaret farkı not olarak listelenir. `abst@ype T = $extype "tür"` ile
bildirilen tür (`UniformLoc`) değerle geçtiği her yerde C'deki türle birebir aynı
olmalıdır; tanınmayan tür de hatadır. Birim testleri `c_bindings_rules`'tur.
C yalnızca üçüncü taraf (X11, GL), libc ve çekirdek sistem çağrıları için
kullanılır; proje mantığı ATS2'dedir.
`tools/lint/c_arith.py` (C-ARITH; CTest `c_arith`, birim testleri `c_arith_rules`) üretilmiş
C'de prelude'un kanıtlanmamış `int`/`lint`/`llint` aritmetiği çağrılarını (`atspre_g0int_add_int`
vb., g0 ve g1; ad listesi lint içinde sabit, kanıtlı yolun `_int32`/`_int64` adları sayılmaz) sayar. `--debug2` konum yorumları her çağrıyı yazan ATS dosyasına bağlar (bir
başlığın fonksiyonu onu içe alan her birimde sayılır); sayı modül başına
`tools/lint/c_arith.toml [checked_calls]`'ta dondurulur: üstü de altı da reddedilir (tablo
indirilene kadar), ATS035 tabloyu HEAD'e karşı korur. `check-build`'den sonra koşar;
`--freeze` döker, `--unit src/...dats` bir birimin kaynak dökümünü verir.
`tools/lint/os_calls.py` (OS-CALLS; CTest `os_calls`, birim testleri `os_calls_rules`) programın sistemden
istediği her adı nesne dosyalarından okur ve `tools/lint/os_calls.toml` ile karşılaştırır. Tablo her adın standardını
yazar (ISO C, POSIX.1-2008); yalnız tek bir sistemde ya da kütüphanede bulunan adın kullanılabileceği dizinleri ve öbür
sistemdeki karşılığını da yazar. Tabloda olmayan ad (S001), kimsenin kullanmadığı satır (S002), arka uç dizinleri dışında
POSIX (S003), adı yazılı dizin dışında sisteme özgü ad (S004) ve C başlıklarını POSIX'ten fazla açan makro (S005)
reddedilir. Release derlemesinde, `check-build`'den sonra koşar; `--list` adları dosyalarıyla döker.
`tools/lint/ats_ast_check.py` (CTest `ats_ast_check`, birim testleri
`ats_ast_check_rules`) kapıya derleyiciden ikinci bir görüş verir: her
`src/`, `tests/` ve `tools/script/` `.dats`/`.sats` birimi için
`patsopt --jsonize-2` (makro/`#include` sonrası seviye-2 AST) koşar, sonuçlar
`build/ats_ast_cache` altında dosya özetiyle önbelleğe alınır. Görür:
`unsafe.sats`/`$UN`, `castfn`, `praxi`, gövdesiz `prfun`, `assume` (sahip
listesine karşı), `g1ofg0`/`g0ofg1`, `case-`/`val-`, satır içi C, `mac#`/`ext#`/
`sta#` bağlamaları, `extern val`, `$extval`, `$extfcall`, `$effmask*`, `$raise`,
`try`, `exception`, `while`/`for`, ham `ptr0_get/set`; politika
`ats_purity.toml`'dan okunur. Hata: politikaya aykırı yapı (`gate=MISSED`
regex kapısının kaçırdığı, `gate=flagged` ikisinin de gördüğü) ve patsopt'un
okuduğu ama kapının hiç taramadığı dosya (ör. ATS dışı uzantılı `#include`).
Not: kapının işaretlediği ama AST'de karşılığı olmayan yapı, hiçbir birimin
okumadığı `.hats`. Göremedikleri: makro kullanımlarının açılımı, statik
bildirimler (`$extype`), düz `case` kapsamı, ATS006/ATS010..ATS016 ve C
kaynakları; bunlar regex kapısında kalır. Çıktı:
`event=ats_ast_check status=ok|failed files=N errors=E notes=K`.
Bu dosyayı büyütmek güvenilen tabanı (TCB) genişletmek demektir ve gerekçe ister.

- **İndeksli tampon (`BufN(n)`):** Kapasite `n` statik indekstir. `bufn_get`,
  `bufn_set`, `bufn_get32` ve `bufn_set32` kanıtlı indeks alır; hata yolu yoktur.
  `bufn_get32` sözcüğü tek yüklemeyle `mem_i32` C bağlamasından okur ve `I32` döndürür
  (C `int` 32 bittir: `tcb.toml`, `c_int_is_32_bits`); bağlamanın C'deki aralık sınaması
  kanıtlı indeks için ulaşılamaz. Tablo sözcüğünü baytlardan birleştiren okuyucu yazılmaz. Dinamik bir ofset, sahibin sayısına karşı düz
  bir dalla bir kez ayrıştırılır ve kaçırma çağırana açık sonuç olarak döner. Sahip olunan bir `Buf`
  kopyasız olarak `val [n:int] b = buf_index_open(buf)` ile açılır ve
  `buf_index_close` ile geri döner. Bayt ve sözcük erişimi yalnız `BufN` ya da
  toplam tarama ilkelleriyle (`buf_peek`, `buf_range_eq`, `buf_find_byte`) yapılır;
  dinamik ofsetli `buf_get`/`buf_set` ailesi yoktur.
  Statik indeksin dışına çıkan erişim derlemede reddedilir (`bufn_index_type_error`).
  Kapasite ve uzunluk tipte `Sz`'dir (≤ 2^30−1): `bufn_capacity`, `bufn_len`, `buf_cap`,
  `buf_len` ve `bufn_reserve` bunu döndürür; `SZ_MAX`'ı aşan istek ayrı bir denetim gerektirmez,
  `mem.dats` onu tek yerde durdurur.
  Bayt aralığı kopyaları kanıtlıdır: `bufn_copy(dst, d, src, s, k)`, `bufn_move(b, d, s, k)` ve
  `buf_append_range(dst, src, s, k)` kaynak ve hedef aralığını tipte ister (`d + k <= n`,
  `s + k <= m`); çalışma zamanı denetimi, ret yolu ve sessiz kırpma yoktur (tek `memmove`,
  aralıklar çakışabilir). Aralığı çalışma zamanında denetlenen eski kopyalar `src`'den kalktı
  (ATS034 tablosu boş); `buf_append_at` yalnız kendi sözleşme testinde (`buf_append_at_contracts`) durur.
  Testler: `bufn_copy_contracts`, `bufn_copy_range_type_error`.
- **Metin kaynağı taramaları (`src/data_text/source`):** Satır taramaları yalnız tipli aralık alır:
  `text_line_span`, `text_find_span`, `text_skip_span`, `text_hex_span`, `text_field_span`,
  `text_decimal_span` ve `text_token_is` `{p <= endpos}` doğal konum ister ve sonucu aynı aralıkta
  döndürür; reddedilecek girdi olmadığından modül günlük basmaz. Düz `int` konumlu okuyucular
  yalnız test fikstürlerindedir (`tests/support/test_text_scan.hats`).
- **Tipli diziler (`arrayptr`):** yalnız `mem` yüzünden ayrılır, büyütülür, bırakılır
  (`mem_array_make_elt`, `mem_array_make_range`, `mem_array_make_list_vt`,
  `mem_array_ptr_alloc`, `mem_array_grow`, `mem_array_free`, `mem_array_ptr_free`; birim
  `src/mem_array.hats`'ı içe alır) ve `mem_live` sayımına girer. Bırakma, dizinin statik
  boyutundaki sayıyı ister; sahip kayıt bu sayıyı (`int(n)`) dizinin yanında tutar. Bayt sayısı
  taşan çarpım kurulmadan kabul edilir (`n` önce `SZ_MAX / sizeof` ile karşılaştırılır); eleman
  sayısı da tipte sınırlıdır (`n <= SZ_MAX`). Prelude'un
  `arrayptr_make_*`/`arrayptr_free`/`array_ptr_alloc`/`array_ptr_free` çağrıları doğrudan
  kullanılmaz.
  `&Buf` tutan kod `buf_index_var(b)` ile değişkeni yerinde `BufN(n)` görünümüne
  çevirir, işini yapar ve `buf_unindex_var(b)` ile geri döner. Örnek:
  `os/vault_path.dats` dizin girdisi adları. Kısıt: ATS çözücüsü doğrusal
  aritmetik kanıtlar; `y*stride + x` gibi değişken çarpımlı indeksler statik
  kanıtlanamaz ve dinamik `Buf` erişiminde kalır.
- **Sekme yürüyüşçüleri:** `tab_walk.hats` içindeki `tabs_at` / `tabs_each`, yerel
  şablon örneğiyle (`implement tab_at$work<>(...) = ...`) bir sekmeye yerinde,
  ayırmasız ve kuyruk özyinelemeli olarak işlem uygular. Not: yerel şablon
  örnekleri doğrusal (`!Buf`) değer yakalayamaz.
- **Sonlanma primitifleri:** Süreci durduran C'ye bağlı tek bildirim
  `airlock.sats` içindeki `anth_die_void/int/box` ailesidir (ATS008).
- **Ortak hücre ve kilit:** İş parçacıklarının paylaştığı çekirdek hücreleri düzdür ve kendi
  mutex'lerinin altında okunup yazılır; kilitsiz protokol, `trylock` ve atomik kestirme eklenmez.
  Kilidi alan bağlama doğrusal bir izin verir (`RingHeld(w, r)`, `HeapHeld(h)`, `ArenaHeld(l)`,
  `PoolStartHeld`), hücrenin bağlaması o izni ister, bırakan onu tüketir: kilitsiz erişim, başka
  kilidin izni ve açık kalan kilit derlenmez (`lock_*_type_error`). İznin kurucusu `local` bloğun
  dışında görünmez. Aynı anda en çok bir kilit tutulur; kilit altında iş koşmaz, ayırma, günlük ve
  süreç durdurma olmaz.
- **Sonlanmayan döngüler:** İşçi döngüsü ve dolu sonuç halkasını bekleme
  (`worker_loop`, `push_result`) toml'daki
  `[[nonterminating]]` listesinde gerekçeleriyle durur (bkz. §5).
- **Payload'lı datatype:** Bir dağıtımı jokersiz kılmak için kurucuyu gruplamak
  gerektiğinde (`ContextAction`), payload'lı tip `datavtype` yapılır ve
  `~` eşlemesiyle tüketilir. Alt gruplar nullary `datatype` olarak kalır; bu yüzden
  kutusuzdur. Nonlinear payload'lı `datatype` her kurulumda kutu sızdırır (BUG-036).

### 2.4 Modül Sınırları (`tools/lint/ats_modules.py`)

Her modül `src/` altındaki bir dizindir. Dışarı açılan tek ucu, doğrudan o dizinde
duran `.sats` dosyalarıdır. `private/` altındaki her şey, `*_internal.*` dosyaları
ve bütün `.dats`/`.hats` grupları modülün içidir. Modüller iç içe paketlenir:
`D/private/` yalnızca `D` altındaki dosyalara açıktır (alt modüller dahil); kardeş
ya da dış modüllere kapalıdır. `src/` kökü paket değildir. `src/foundation/` ve
kökteki `.hats` başlıkları herkese açık ortak başlıklardır.

| Kural | Yasak |
|---|---|
| M001 | Kendisini içermeyen bir modülün özel dosyasını `staload`/`#include` etmek |
| M002 | Kendisini içermeyen bir modülün `.sats`'ında bildirilen fonksiyonu `implement` etmek (bildirim, uygulayan modülün açık yüzüne taşınır) |
| M003 | Başka bir modülde uygulanan fonksiyonu `extern fun` ile yerel bildirip açık yüzü atlamak |
| M004 | `tests/<alan>/` altındaki bir testin, alanın sınadığı modül dışında bir modülün özel dosyasını içe alması (`folds`→`data_ast/folding`, `font`→`data_font`, `text`→`data_text`; diğer test alanları yalnız açık yüzü görür) |
| M005 | Ham dış dünya yüzlerini (`RAW_FACES`) `src/ingress/`, `src/os/`, `src/win/` ve bunların arka uçları (`RAW_FACE_OWNERS`) dışında içe almak (tablo `ingress.toml [raw_face_importers]`, boş) |
| M006 | Ingress yüzünü (`src/ingress/*.sats`) kabuk dışında içe almak; testler muaf |
| M007 | Etki yüzlerini (`os/diag.sats`, `core_runtime/performance.sats`, `gfx_gl/gl.sats`) etki bölgesi dışında içe almak: modül başına sayılır, `ingress.toml [effect_face_importers]`'ta dondurulur; üstü de altı da reddedilir (tablo indirilene kadar), `--freeze-effects` döker |
| M008 | Kabuk yüzlerini (`os/diag.sats`, `os/selftest_fixture.sats`) sahipleri, `src` kökü, `core_runtime` ve adı yazılı etki dosyaları (`EFFECT_FILES`: `application/render_effects.dats`, `application/tree_effects.dats`) dışında içe almak. M007'den farkı `ui_workspace/application`'ın içini de görmesi ve dosya başına bakmasıdır; tablo `ingress.toml [shell_face_importers]` yalnız iner, `--freeze-shell-faces` döker. Sınıflandırılmamış yeni bir `src/os/*.sats` yüzü de reddedilir |
| M009 | Bir arka uç dizininin (`BACKENDS`: `gfx_gpu`, `gfx_gl`…) dosyasını dizinin dışından içe almak; yalnız adı yazılı kapılar (`BACKEND_DOORS`) açıktır. Program ortak yüze göre derlenir, tek bir arka uca bağlanamaz |

Kapı pre-commit kancasında (`--staged`: index anlık görüntüsü) ve `ats_modules` /
`ats_modules_rules` ctest'lerinde koşar. Böylece her modül yalnızca açık `.sats` yüzü bilinerek bağımsız bir alt
ajana verilebilir. Bilinen açık yüz döngüleri: `data_ast/document` ↔
`data_ast/layout` (belge yerleşim tamponunun sahibi), `ui_workspace/workers` ↔
`ui_workspace/visual` ve `search/parallel` (genel iş havuzu iki iş tipini taşır).

---

## 3. Okunabilirlik, Kayıtlar ve Performans

- Anlamlı sayılar birimleri belirtilmiş sabitlere taşınır: `*_WORDS`,
  `*_BYTES`, `*_PIXELS`, `*_MS`.
- İlk tahsis kapasiteleri isimli politikalardır. Kaydı oluşturan alan ve kelime
  sayısından bayt boyutunu türetin; aynı boyutu farklı yerlerde tekrar
  tanımlamayın.
- Konu klasörlerinde `.sats` ve uygulamaları birlikte tutulur. Özel `.hats`
  grupları sahibinin çeviri birimine aittir; bağımsız bağlanan modüller değildir.
- Kaynak taşındığında ATS yüklemeleri, C başlıkları, CMake grupları, araçlar,
  negatif derleme testleri ve belge bağlantıları birlikte güncellenir.
- `!Buf` ödünç verir; `Buf` tüketen arayüz sahipliği aktarır. `bufn_get32`/`bufn_set32`
  kelime indeksi, `bufn_get`/`bufn_set` bayt indeksi alır; `buf_len`/`buf_ensure` bayt
  sayar. `buf_zero` uzunluğu sıfırlar; önce `buf_zero`, sonra uzunluk verilir
  (`bufn_set_len`, `buf_extend`).
- Katlama görünürlüğü görsel izdüşümden önce eşzamanlı güncellenir; satır/AST
  eşleştirmelerinde $O(L+N)$ monotonik imleç veya ikili arama kullanılır.
- Katlama bölgesi sıralaması sahip satırına göre kararlı, aşağıdan yukarı birleştirme
  sıralamasıdır ($O(R \log R)$).
- **Hedef işlemci ve önbellek satırı:** İkisi de derleyen makineye göredir (`-march=native`, L1 satırı). Başka makine
  için `cmake … -DANTHRACITE_MARCH=x86-64-v3 -DANTHRACITE_CACHE_LINE=128` (satır 64, 128 ya da 256; `MARCH` verilip satır
  verilmezse 64) ya da `ANTHRACITE_CACHE_LINE=128 ./compile.sh -r --march x86-64-v3`. Boş değer varsayılana döner.
- **Derleme Bayrakları:** `-Wall -Wextra -Wshadow -pedantic` zorunludur;
  `-Werror` ve varsayılan `ASan` (GLX bağlam uyumsuzluğu nedeniyle) üretim
  derlemesinde kapalıdır, CPU testleri `ANTHRACITE_SANITIZERS=ON` ile ayrıca
  sınanır.

### Biçimlendirme (her commit öncesi zorunlu)

ATS kaynağı (`.sats`, `.dats`, `.hats`) değiştiyse commit'ten önce bütün depo
`atsfmt` ile **tam olarak `width=100`** ayarında biçimlendirilir. Başka genişlik
kullanılmaz, elle biçimlendirme bunun yerine geçmez. `atsfmt`, `patsopt` için
kendi projesinin `nix-shell` ortamını ister:

```bash
nix-shell /home/emrehan/kod/kod/atsfmt/shell.nix --run "/home/emrehan/kod/kod/atsfmt/dist-newstyle/build/x86_64-linux/ghc-9.10.3/ats-format-0.2.0.25/x/atsfmt/build/atsfmt/atsfmt --config width=100 /home/emrehan/kod/kod/anthracite/"
```

Sıra: biçimlendir, aynı komutu `--check` ile çalıştırıp fark kalmadığını gör,
sonra derle ve testleri/lint kapılarını çalıştır. Biçimlendirme gerekçe yorumunu
işaretlediği satırdan ayırabilir; `ats_purity` bunu yakalar, yorum satırın hemen
üstüne alınır.

Pre-commit kancası staged `.sats`/`.dats`/`.hats` dosyalarının index kopyasını
`atsfmt --check --config width=100` ile denetler ve biçimsizse commit'i durdurur. İkili
`$ANTHRACITE_ATSFMT` (ikili ya da sarmalayıcı betik) ya da `PATH`'teki `atsfmt`'tir;
`atsfmt` önce `patsopt`'a ayrıştırdığı için `patsopt` `PATH`'te ya da `$PATSHOME/bin`'de
olmalıdır. İkisinden biri yoksa denetim uyarıyla atlanır (eksik araç commit'i durdurmaz).

---

## 4. Test kapısı ve belge eşlemesi

- `check-build` bütün yürütücüleri derler, `check` ardından CTest'i çalıştırır.
- Grafik testlerde geçerli ekran gerekir. Testler yalnız Xephyr `:5` ekranında (`:5.0`), ekran
  görüntüsü turları `:6.0` ve `:7.0`'da koşar; kullanıcının masaüstü
  `:0`'da asla koşmaz. Sonlu durum matrislerini tamamen
  tarayın; parametreli/büyük uzaylarda sınır, özellik, uyumluluk ve negatif
  tip testlerini birleştirin.
- `selftest_fixture_open`, varsayılan olarak geçici fixture dizinini
  `ANTHRACITE_CONFIG_DIR` olarak ayarlayıp kullanıcının `~/.config/anthracite`
  yapılandırmasını korur.
- `mem_live` yalnız proje sayacına kaydedilmiş tahsisleri ölçer: `Buf` yükü ve `mem` yüzünden
  ayrılan tipli diziler (`mem_array_*`, `src/mem_array.hats`); X11/GPU/stb tahsisleri ve kutulu
  ATS kurucuları dışındadır. `live=10904134` Release `--selftest` bütçe satırında (`DISPLAY=:6.0`, tipli diziler
  sayılırken) gözlenen referanstır.
- Bulunan eski davranış hatalarını [hata listesine](olasi_hatalar.md) kanıt ve
  yeniden üretmeyle yazın. Belgelerde bulunmayan API'ler uygulanmış gibi
  gösterilmez.
- Yazı tipi conformance testleri (`*_font_conformance`, `native_text_shape_conformance`)
  varsayılan olarak depodaki yüzlerle kaydolur: `ANTHRACITE_OT_LATIN_TTF` =
  `vendor/fonts/dejavu-sans-mono/DejaVuSansMono.ttf` (2.37), `ANTHRACITE_OT_ARABIC_TTF` =
  `vendor/fonts/notonaskh-arabic/NotoNaskhArabic-Regular.ttf` (2.019); `-D` ile değişir.
  `ANTHRACITE_OT_KERN_TTF` (DejaVu Sans) depoda yok: `gpos_pair_font_conformance` yalnız
  `-D` verilince kaydolur.
- Atlanan test (exit 77) `check`'i düşürür: `tools/test/ctest_strict.py` CTest'i JUnit
  raporuyla koşar, atlananları adı ve `SKIP` satırıyla listeler. Tek istisna: tam koşuda
  `perf` etiketli bir testin "machine busy" atlaması `check-perf`'e ertelenir; `check-perf`
  (`ctest -L perf --parallel 1`) her atlamada düşer. Bilerek kabul:
  `ANTHRACITE_ALLOW_SKIPS=all` ya da `=ad1,ad2` (yine listelenir). Kuralların testi
  `ctest_strict_rules`.
- Tam doğrulama `tools/verify/verify.sh` ile, her zaman paralel koşar; derlemeyi yalnız bir kez bekler:
  - `SONUC TEMIZ` yazarsa her şey geçti; `SONUC FARKLI` yazarsa başarısız işi ve günlük klasörünü gösterir.
  - Girdiler, referans çıktılar ve karşılaştırma araçları `.cache/verify/{in,ref,harness}` altındadır (1,9 GB,
    git'te değil; `git clean -x` siler). Araçlar `src` yüzlerini çağırır: değişen imza onlara da işlenir. Referans ağaç `8190bd06`; bilerek değişen davranış dışında referans yenilenmez.
  - Temiz derleme bitince şu işler aynı anda başlar: lint'ler, testler ve golden (`:5.0`);
    iz, resim ve matematik karşılaştırmaları (`:5.0`); iki ekran görüntüsü turu (`:6.0` ve `:7.0`).
  - İki ekran turu aynı ekranı paylaşmaz: birbirinin odağını ve görüntüsünü bozar.
  - Performans bütçesi en sonda, tek başına koşar; `RUN_SERIAL` testlerin ayarı değişmez.
  - Bütün işler `ANTHRACITE_VERIFY_CORES`'taki çekirdeklerde kalır (ör. `6-11,18-23`; verilmezse 0–11). Ekran turları
    listenin son üçte birini kendisi kullanır: yük
    altında pencere görüntü alınana kadar çizilemez ve sahte fark çıkar.
  - `verify.sh --all` ardından öbür Linux sürümlerini de sıfırdan derler ve sınar: `cpu-x11`, `gl-wayland`, `cpu-wayland`,
    `musl-x11`, `musl-wayland` (`tools/verify/all.sh`). `--only AD,...` yalnız onları alır, `--dry-run` yapacağını yazar.
    Wayland için `ANTHRACITE_WESTON` weston'ın yoludur.
  - Aynı `build/` üzerinde aynı anda yalnız bir doğrulama koşar.
  - `:5`, `:6` ve `:7` açık kalır, koşu bitince kapatılmaz; yalnız kapalıysa yeniden açılır.
  - Tam doğrulamadan önceki ön kontrol derleme, lint ve ilgili testtir; bütün testler iki kez koşmaz.
- Davranış parmak izi (`golden` etiketi; `face_raster_golden` ve `broken_face_golden` dışında ekran gerekmez): `shape_golden` (metin kümesi ×
  vendor yüzleri; glif başına gid, kaynak, küme, ilerleme, ofset, bağ, ligatür bileşeni),
  `outline_golden` (vendor yüzlerinin bütün glifleri; her 64. glif açık + yüz başına
  SHA-256), `layout_golden` (`tests/folds` notları 40/160/700 px ve üretilmiş not 160 px,
  iki kipte satır/düğüm geometrisi; üretilmiş not 24..400 px tarama özeti). `face_slots_golden`
  (yedek, sembol ve emoji yuvası takılı, geri alınmış, boş ve değiştirilmişken glif kimliği,
  ilerleme ve anahat), `face_raster_golden` (`:5.0` ister: kod noktasından çizime yedekleme sırası,
  atlas pikselleri, reddedilen yüz dosyaları), `image_fixture_golden` (`make_png`/`make_jpg` baytları). Çıktı
  `tests/support/golden_check.py` ile bayt bayt karşılaştırılır; test golden'ı asla yazmaz.
  Bilerek değişen davranışta yeniden üretim: `cmake --build build --target golden-update`,
  sonra farkı gözden geçir.

---

### ThreadSanitizer paketi

Yarışlar tiple ifade edilemez; `tsan` etiketli testler ayrı bir dizinde TSan ile koşulur:

```
cmake -S . -B build-tsan -DANTHRACITE_TSAN=ON
cmake --build build-tsan --parallel 8 -- -k
cd build-tsan && ctest -L tsan --output-on-failure
```

Etiketli testler: `arena_contracts`, `kernel_stress_{pool,ring,arena,stats}`
(`tests/runtime/kernel_stress_contracts.c`: havuz başlatma yarışı, dolu sonuç
halkası, arena başlatma ve iş parçacığı devri, istatistik satırları),
`closed_tab_contracts`, `opt_spec_table`, `edit_wrap_contracts`, `caret_follow_contracts`,
`parallel_wrap_contracts`, `parallel_search_contracts`.
Beklenen çıktı sıfır `WARNING: ThreadSanitizer`. Varsayılan derleme değişmez.

## 5. Dürüst Sınırlar (Kanıtlanamayanlar)

- **C kütüphanesi sözleşmeleri:** `snprintf`/`fgets`'in kapasiteye uyması,
  `calloc`'un sıfırlaması, POSIX dosya/soket çağrılarının davranışı ATS2
  dışında kalır.
- **İşaretli tamsayı aritmetiği tipte kanıtlanır:** ATS2 tamsayıları matematiksel kabul eder;
  C'de işaretli taşma tanımsızdır. `src`'deki her `int` işlemi kanıtlıdır (C-ARITH 0); prelude'un
  düz `int`/`lint`/`llint` işlemleri sınamasız C'dir ve C-ARITH yenisini reddeder. Eski çalışma anı
  yönlendirmesi (`checked_int.cats`, `anth_checked_*`) A9'da silindi. `src/airlock.cats`, CMake'in
  `_ATS_CCOMP_PRELUDE_USER_` tanımıyla her üretilmiş C dosyasına prelude'dan sonra eklenir (platform
  varsayımlarının `_Static_assert`'leri). Kasıtlı mod-2^n aritmetiği 64 bitte hesaplanıp `airlock_i32`
  ile daraltılmalı ya da işaretsiz türde yazılmalıdır.
  Sözleşme testleri: `int_overflow_abort` artık bir derleme reddi testidir (kanıtlı dosyada taşan
  toplama, çarpma ve `INT_MIN / -1` patsopt'ta reddedilir: `tests/memory/int_overflow_reject_*.dats`);
  `int_overflow_contracts` aynı işlemlerin sığdığı uçta UBSan altında tam hesaplandığını sınar.
- **Kanıtlı aritmetik (geçiş):** `#include "foundation/arith_strict.hats"` içeren dosyada
  `int` üzerindeki `+ - * / %` ve tekli `~`, `foundation/arith.sats`'ın kanıtlı işlemleridir:
  sonucun int32'ye sığdığı (`ADD_FITS`, `SUB_FITS`, `MUL_FITS`; çarpanlardan biri sabit),
  bölenin pozitif olduğu (`/`, `%` doğal bölme) tipte kanıtlanır; işaretli bölme
  `arith_div`/`arith_mod` sıfırdan farklı bölen ister ve `MIN / -1`'i dışlar (sessiz 0 yok).
  Değişken × değişken çarpım `arith_mul_bounded{A,B}` ve bir kez kanıtlanan
  `arith_mul_bound_lemma` ile yapılır. Aralığı bilinmeyen düz `int` üzerinde bu işleçler
  derleme hatasıdır. Kanıtlı işlemler `airlock.sats`'taki bağlamalarla prelude'un sınamasız
  `atspre_g0int_*_int32` komutlarına iner; bunun dayandığı "C `int` 32 bittir" varsayımı
  `tools/lint/tcb.toml`'da adıyla (`c_int_is_32_bits`) durur. Büyüklük sınıfı `Sz` ≤ 2^30−1.
  İlk kullanıcı `data_ast/folding`: 512 MiB'tan büyük metin, 2^30−1'den çok satır ya da
  2^26−1'den çok kayıt katlanmaz (`event=fold_table status=rejected`). İkinci kullanıcı
  `mem.dats` (ve `foundation/checked_ix.hats`'ın nöbetçisi): `Buf` kapasitesi ve uzunluğu tipte
  `Sz`; `SZ_MAX`'ı aşan ayırma, büyütme, ekleme ya da tipli dizi `mem.dats`'ta tek yerde
  durdurulur (`event=mem_capacity status=failed`, testi `mem_capacity_abort`). Testler:
  `arith_contracts` (uç değerler, UBSan), `arith_{add,div,mul,plain}_type_error`.
- **Kanıtlanamayanların listesi:** `tools/lint/tcb.toml` (derleyici ve prelude, C `int`
  genişliği, küçük-endian konak (`little_endian_host`: `bufn_get32` yerel yükler, `bufn_set32` ve tablolar küçük-endian), gcc, sınır C, libc/X11/GL, canlılık, bellek tükenmesi).
- **FFI imzaları:** `mac#` imzalarının C tarafıyla uyumunu derleyici denetlemez;
  parametre sayısını, tür sınıfını ve genişliği `c_bindings` karşılaştırır. İmzadaki
  aralık ve etki bilgisi C tarafında kanıtlanmaz.
- **Çalışma zamanı çekirdeğinin C sınırı (tek adaptör başlığı):** Ayırıcı
  (`core_runtime/kernel/arena.dats`), işçi havuzu (`kernel/workers.dats`) ve
  iş parçacığı başına sayaçlar (`kernel/thread_stats.dats`) ATS2'dir. Release
  derlemede bunların altında kalan C yalnızca `src/core_runtime/kernel/kernel.cats`
  dosyasındadır ve şunlardan ibarettir:
  - kök hücrelerin depolama bildirimleri (statik diziler, `_Thread_local`
    hücreler, `alignas(ANTH_CACHE_LINE)` yerleşimi ve `_Static_assert` boyut denetimleri);
  - tek satırlık, döngüsüz ve dalsız erişimciler: düz hücre okuma / yazma, mutex al / bırak,
    koşul bekle / uyandır, yalnız sayan ya da numara dağıtan `relaxed` atomikler. Sistem çağrısı
    burada yoktur: bellek, iş parçacığı, saat ve sayaç `src/os` yüzlerinden istenir, çağrılar
    `os_posix/base` ve `os_linux/base` altında doğrudan bağlıdır. İşlemci sorularının hücreleri aynı
    kurallarla `src/os_linux/base/machine.cats`'tadır;
  - kutu aktarımı: bir ATS kutusu (iş, sonuç) halkaya işaretçi olarak girer ve
    aynı tipte çıkar; yalnız dört bildirim, gövdeleri ATS2'dedir (`anth_workers_submit`, `anth_workers_take`,
    `anth_search_park`, `anth_search_unpark`);
  - bağlantı için zayıf (`weak`) varsayılanlar (işçi kancası bağlı değilken iş koşarsa
    `event=worker_run status=failed` ile durur).

  Her indeks (iş parçacığı satırı, işçi, halka, yuva, CPU, segment, sayfa,
  boyut sınıfı) makroya ATS2 bildiriminin statik sınırıyla ulaşır. Her sistem
  çağrısı sonucu kullanılmadan önce ATS2'de denetlenir; başarısızlık "veri yok"
  sonucu olarak orada kalır, kutusuz bir sonuç tipiyle (`~1` = yok) taşınır ve
  çekirdek hiç tahsis yapmaz. Bellekten geri okunan adresler (boş listeler,
  uzak bırakma listeleri, önbellekteki aralıklar) rezervasyon ve
  segment başlığıyla doğrulanır; ihlal hafızayı bozmak yerine programı durdurur.
- **ATS2'nin kanıtlamadığı:** Tip, hücreye kilitsiz erişilmediğini ve kilidin bırakıldığını
  söyler; mutex'in öbür iş parçacıklarını dışladığı ve bellek erişimlerini sıraladığı POSIX'in
  sözüdür (`boundary_c`, `platform_libraries`). Bir kutunun bir yuvaya bir kez girip bir kez
  çıkması halka protokolüyle ve çalışma zamanı denetimiyle (yanlış kullanımda
  durma), kayıp uyandırma olmaması kodun yanındaki gerekçeyle (`sleep_once`) sağlanır, tiple
  değil. Bu yüzden `-DANTHRACITE_TSAN=ON` derlemesi, `kernel_stress_*`,
  jitter'lı paralel eşitlik sözleşmeleri ve donanım sayaçlı ölçekleme testleri
  denetim olarak kalır.
- **Kaldırılan eski C:** `arabic.cats`, `text_layout.h`, `ucd_data.cats`
  (C Arapça şekillendirme ve yerleşim), `gl.cats` unifont yükleyicisi ve
  bitmap yedeği silindi. Metin yalnız native motorla çizilir; native oturumu
  olmayan bir Font ile metin çizmek sözleşme ihlalidir
  (`event=font_text status=failed`). Vault yolu çözümü ATS2'dedir
  (`os/vault_path`). Programda kalan tek eski C döngüsü `src/os/cstr.cats`'tadır. Geliştirici aracı
  `perf_sampler.c` yalnızca `-DANTHRACITE_PROFILER=ON` ile derlenir (Release'te
  kapalı). Bu dosyalar saflık kapısında dondurulmuştur: döngü sayıları yalnız
  azalabilir (`[legacy_c_loops]`).
- **Sonlanma değil, canlılık:** `[[nonterminating]]` listesindeki fonksiyonlar
  bilerek sonlanmaz (işçi döngüsü) veya başka bir iş parçacığının ilerlemesini
  bekler (dolu sonuç halkası). Mutex ve koşul beklemesi tipte görünmez: kilit altındaki işler
  kısa ve sonludur; sistem çağrısı yalnız başlatmanın ve bellek işlemenin (`mprotect`) kilidinde vardır. ATS2 yalnız sonlanmayı
  kanıtlar; bunların ilerlemesi `pool_scaling_contracts`,
  `parallel_*_contracts` ve TSan koşusuyla sınanır, tiple değil.
- **Bilgi taşımayan yükseltme:** `airlock_int`, `int` değerini `[i:int] int(i)`
  tipine çevirir ve hiçbir olgu iddia etmez. Bu yüzden çalışma zamanı denetimine
  gerek yoktur; kullanan her sınırı yine kendisi sınamak zorundadır.

---

## 6. Çalışma kuralları

- **Commit mesajları Türkçe** yazılır, ortak yazar satırı eklenmez. Push yalnız kullanıcı isterse yapılır.
- **Kullanıcı verisine dokunulmaz.** `~/.config`'e yazılmaz; denemeler `ANTHRACITE_CONFIG_DIR`
  ile bir kopya üzerinde yapılır. `obsidian_notlar` kasası salt okunurdur.
- **Perf bütçeleri** (`tests/performance/perf_budget.py`) yalnız düşer. Yükseltmek gerekirse
  gerekçesi yazılır.
- **Test beklentileri değişmez.** Bir test uyarlanırsa aynı özelliği sınamaya devam etmelidir.

### Dallar

- **Ana geliştirme dalı:** `master`.
- **Uzak depodaki eski dallar:** `v2`, `ats2-kernel-parallel`.
- `.claude/worktrees/` altındaki günlük dosyaları geliştirme için tutulur ve git'e girmez.
