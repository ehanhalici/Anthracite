# todo.md — devam dosyası (Ingress + bellek monadı çalışmaları)

Bu dosyayı okuyan ajan, kaldığı yerden devam edebilmeli. Önce **Kurallar**'ı, sonra **Kalanlar**'ı okuyun.
Tarih: 2026-11-27. Ana dal: `ats2-purity-gate` = `1af68ac8`. Hiçbir şey push edilmedi (push YOK).

---

## 1. Kurallar (kullanıcı kararları, değişmez)

- **Testler YALNIZ Xephyr `DISPLAY=:5.0` üzerinde** (i3 3. workspace). Kabuk `DISPLAY=:0` devralır — o kullanıcının masaüstü, ASLA kullanma. Her komuta açıkça `DISPLAY=:5.0` yaz; araçlarda `env["DISPLAY"]=":5.0"` ata, `setdefault` kullanma. Emin değilsen çocuk sürecin `/proc/<pid>/environ` kaydına bak (`pgrep -x document_perfor`).
- Türkçe commit mesajı, ortak yazar/atıf satırı YOK, push YOK. Varsayılan dalda değil, `mem-*` ya da `wave*` dalında çalış, sonra `ats2-purity-gate`'e `--ff-only` birleştir.
- C yalnız X11/libc/GPU için; yeni C mantığı yok (`kernel.cats` yalnız depolama/makro). `$UN`, `castfn`, `praxi`, yeni `airlock_nat` YASAK.
- Sessiz varsayılan yok: geçersiz girdi = ret + `event=... status=rejected reason=... fallback=<ad>` logu.
- Perf bütçeleri (`tests/performance/perf_budget.py`) yalnız düşer (ratchet). Test beklentileri değişmez; negatif (beklenen-hata) testi uyarlanırsa aynı özelliği sınamaya devam etmeli ve bu gösterilmeli.
- `[[nonterminating]]` / `[[bounded_recursion]]` listelerine ve `tools/lint/ingress.toml`'a satır EKLENMEZ.
- Opak sahipler 10 (Ingress, WorkerIngress dahil); bölge monadı eklenirse bilinçli olarak 11.
- `~/.config`'e yazma; uygulama denemeleri `ANTHRACITE_CONFIG_DIR=<kopya>` ile. `obsidian_notlar` salt okunur.
- Kök dizindeki izlenmeyen dotfile'ları (`.bashrc`, `.claude/`, `.agents/skills/`, `build-verify/` …) commit etme. `tools/font/font_probe.dats`'taki yerel değişiklik kullanıcınındır, dokunma.
- **Önce CPU, sonra RAM; duruma göre karar** (kullanıcı, 2026-11-28; `.agents/rules/threading_and_memory_layout.md` kural 9–10). RAM ile CPU takas edilir; çatışınca RAM harcanıp CPU korunur. İş parçacıklarının yazdığı ortak yapı yerine iş parçacığı başına kopya: yazılan ortak satır diğer çekirdekleri bekletir (cache satırı geçişi). **Salt okunur veri** cache düzenini bozmuyorsa (iş parçacıkları başladıktan sonra hiç yazılmıyor, yazılan bir alanla aynı satırı paylaşmıyor) ortaklaştırılabilir; bozuyorsa kopya kalır. RAM tasarrufu yalnız A/B'de CPU-nötrse kabul; RAM yine de boşa harcanmaz.
- **Paralellik yalnız tek çekirdek yetmediğinde** (kural 10): bir iş ortalama ~2 GHz tek çekirdekte bütçesini (kare süresi, etkileşim gecikmesi) karşılıyorsa iş parçacıklarına bölüp sonuç birleştirmek aşırı mühendisliktir. Amaç problemi çözen en uygun ve en basit yöntem; paralel yol yalnız ölçülüp uçtan uca belirgin hızlıysa kalır.
- Kullanıcı tercihi: işleri ben (ana ajan) faz faz yaparım; Sonnet alt ajanları yalnız mekanik ve çakışmasız işlerde, denetimde. (Geçmişte alt ajanlar takıldı / doğrulamadan durdu / perf regresyonu getirdi.)

### 1.1 Otonom çalışma kararları (kullanıcı, 2026-11-28)
- **Kapsam:** §4.0 → §4.1 (F5) → §4.2 (F4) sırayla; her biri ayrı dalda, doğrulanmış, ayrı commit, sonra `ats2-purity-gate`'e `--ff-only`. Push yok.
- **§4.0 sonucu:** tek çekirdek bütçeyi karşılıyorsa karar benim: sıralı yolu varsayılan yap ya da worker sayısını azalt / tembel başlat; paralel yol anahtarla kalır, `parallel_*_contracts` geçer.
- **Perf kabulü:** iki turda hedef evrelerin medyanı ≤ +%1; aşarsa gperftools profil farkında değişen fonksiyonlar yavaşlamamış ve toplam CPU artmamışsa kabul (gürültü), aksi halde geri al.
- **İzinli yapısal değişiklikler:** `kernel.cats`'e tek satırlık döngüsüz makro; yeni opak sahip tipi (sayı 10 → 11+, gerekçesiyle); threading kural 2'yi kural 9 koşullarıyla (salt okunur, cache-güvenli paylaşım) esnetmek; bir değişiklik CPU kazandırıp sayaç ayırmasını artırıyorsa perf bütçesini gerekçesiyle yukarı çekmek.
- **F5 hedefi tutmazsa** (tabanı geçemezse): çalışma kendi dalında commit, ölçümler buraya, ana dala alınmaz, F4'e geç.
- **Bozulma:** temiz derleme ya da testler bozulur ve çözülemezse o adımı geri al, nedenini buraya yaz, ana dalı yeşil bırak, sıradakine geç.
- **Xephyr :5 kapanırsa:** `i3-msg -q 'exec --no-startup-id Xephyr :5 -screen 1600x1000 -ac -glamor'`, sonra `[class="Xephyr"] move container to workspace number 3` (§2).
- **Alt ajan yok:** mekanik dönüşümler de betikle, ana ajan tarafından.

## 2. Derleme ve doğrulama (her adımdan sonra)

```
cd /home/emrehan/kod/kod/anthracite
python3 tools/lint/ats_purity.py --all >/dev/null; echo $?      # 0 olmalı
python3 tools/lint/ats_modules.py                              # violations=0
for t in tools/lint/test_ats_*.py; do python3 $t; done          # hepsi OK
rm -f build-verify/*_dats.c                                     # TEMİZ derleme: .sats değişikliği CMake'te izlenmez!
nix-shell shell.nix --run 'cd build-verify && cmake .. >/dev/null && make -j16 all check-build'
nix-shell shell.nix --run 'cd build-verify && DISPLAY=:5.0 ctest -j12'      # 289/289
nix-shell shell.nix --run 'cd build-verify && DISPLAY=:5.0 ctest -L perf'   # loadavg < 3 iken
```
- nix komutları sandbox dışında çalışır. Yarıda kalan derleme **0 baytlık `*_dats.c`** bırakabilir (make onu güncel sayar, bağlamada "undefined symbol" çıkar): `find build-verify -maxdepth 1 -name '*_dats.c' -size 0 -delete`.
- `fonts/` boşsa graphics testleri düşer; worktree'lere `fonts/` (ve gerekirse `.agents/`, boş `src/data_font/legacy`) ana depodan kopyalanır, commit edilmez.
- **Perf A/B:** taban ayrı derlenir (`git worktree add --detach <dir> <commit>`, `cp -r fonts <dir>/`, `cmake -DCMAKE_BUILD_TYPE=Release`, `make document_performance anthracite`). Fixture: `python3 tools/performance/gen_fixture.py <fx>`. Ölçüm: `python3 tools/performance/ab_compare.py BASE NEW <fx> 31 2` (kendisi `:5.0` kullanır), yük < 2 iken. Kabul: hedef evreler tabandan kötü değil (≤ +%1; F5 için ≤ %0).
- **Xephyr :5 kapalıysa** (yeniden başlatma sonrası): kullanıcı onayıyla `i3-msg -q 'exec --no-startup-id Xephyr :5 -screen 1600x1000 -ac -glamor'`, sonra pencereyi `i3-msg -q '[class="Xephyr"] move container to workspace number 3'` ile 3. workspace'e taşı. X soketi ve nix daemon sandbox içinden görünmez: `:5.0` koşuları, nix ve `git worktree` komutları sandbox dışında.
- Sandbox içi ve dışı komutlar `/tmp/...scratchpad` için farklı görünüm görebilir: bir dosyayı yazan ve okuyan adımları aynı kipte çalıştır. Yama üretirken `git diff --no-color --no-ext-diff` (kullanıcının git ayarı harici diff aracı kullanıyor; düz `git diff` `git apply` edilemez).
- **Profil:** `tools/performance/profile_diff.py "$ANTHRACITE_LIBPROFILER" BASE NEW <fx> 16 self|incl`.
- **Piksel:** iki ikiliyle aynı notları `:5.0`'da açıp ekran görüntüsünü `cmp` ile karşılaştır (XTest betiği: Ek C); logda beklenmeyen `rejected` olmamalı.
- **Ayırma sayaçları** (deterministik): `DISPLAY=:5.0 build-verify/document_performance <fx>/vault <fx>/heavy.md read wheel > out.txt; python3 tools/performance/summarize.py out.txt` → `counter.heap_allocs` (tüm ATS ayırmaları), `counter.shape_heap_allocs` (shaping içi), `counter.alloc_calls` (yalnız Buf).

## 3. Bu oturumda yapılanlar (özet)

### 3.1 Ingress katmanı (dış girdi ↔ ispatlı çekirdek ayrımı) — TAMAM
- `src/ingress/` doğrusal yetki jetonu (`absview Ingress`, `WorkerIngress`), `ingress_open` yalnız `main.dats`'ta bir kez (ATS023). Kapılar M005/M006/PX44.
- Faz 1–4, 1b, 6: dosya/not okuma, X11 olayları, config, env/argv/saat/kilit/fontconfig kapıdan tipli girer; çekirdek etki isteği (`src/effect/need.sats` `Need(k)/Answer(k)`) döner, kabuk yanıtlar. Renderer kare başına yanıt hafızası. `ingress.toml` 82 → 0 satır. Worker env kabukta (`worker_config`). Profil saati kabuktan (`Clock`, `Rend.clock`, `Doc.clock`); `performance_now_ns` src'de 0.
- Faz 5/5b/5c ve dalgalar: sfnt, OpenType tablo/lookup, raster/CFF okumaları kanıtlı (`SfntSpanOf(n)`, `OtSpanOf(n)`, `_n` zincirleri, tek indeksleme `font_native_slot_shape`). Düz `ot_u16/u32`, `ot_word16` src'de 0. GDEF mark set bir kez bağlanır (`GlyphMetadataOf(m)`, `OtCoverageBoundOf`). Coverage/classdef bağlamanın GSUB/önbellek/context kısmı (cov 1–5) ana dalda.
- `plat_open` Xephyr bağlantı düşmesine karşı sınırlı yeniden dener + loglar.

### 3.2 Bellek monadı planı — DEVAM EDİYOR
Onaylı plan dosyası: `/home/emrehan/.claude/plans/purrfect-swimming-snowflake.md` (aşağıda §4'te özeti var).

Tamamlanan fazlar (hepsi `:5.0`'da doğrulandı, 289/289, kapılar 0, piksel aynı):

| Commit | Faz | Ne |
|---|---|---|
| `7c79d00d` | F0 | `heap_allocs` (arena kancalarında tüm ATS ayırmaları; perf kapalıyken tek yükleme+dal) ve `shape_heap_allocs` sayaçları; bütçeler; `tools/performance/ab_compare.py`, `profile_diff.py` |
| `7b57832c` | F2a | `GlyphNodeRef` kutusuz bağımlı kayıt `@{found,at}`; 64 dosyada kalıp `@{found=true,at=x}` / `@{found=false,at=_}` |
| `1c5d5b9b` | F2b | `glyph_checked` (çizilen glif başına `Some_vt`) ve data_ast `node_ix`/`text_ix`/`doc_byte_in` (45 dosya) kutusuz; perf araçları `:5.0` |
| `1af68ac8` | F2c | `FrameFound`/`GraphFrameFound` (iç içe lookup adımı başına kutu) kutusuz `@{found,frame}` |
| `1231de09` | F2d | Ilık karede ayırma 425 → 0: plan önbelleği yerinde ödünç (`visual_plans_lend/return`), metin ölçüm önbelleği düz okuma, metin önbelleği kutusuz en-yeni-başa (kutu takası), `FontTextResult` doğrusal mühürlü düz kayıt, oturum yerinde okunur, ham metin oturumun yedek buffer'ında, `leaf_rule` sızıntısı (`Some` kutusu her karede, hiç bırakılmıyordu), `rekey`/iş düğümü/başlık rengi yerinde, medya indeksi doc içinde okunur |
| `5af5a0c5` | F3a | İç içe lookup başına `glyph_context_arena_reset` kutusu yerinde (kaydırma ayırmalarının %28'i); `arabic_boundary_of` karakter başına `Some_vt` → düz kayıt; `doc_visual_node_bottom` düz. Shaping ilk kare 25.797 → 11.546; A/B `visual_prepare` −%2 |
| `924b25d3` | F3b | `GlyphLinkRef` kutusuz bağımlı kayıt `@{at,done,node}` (18 dosya); `native_shape_clear_advances` ve `glyph_position_schedule_execute` koşuyu yerinde günceller. Shaping ilk kare 11.546 → 10.890; A/B nötr |

Kalıp (tekrar kullan): `typedef XRead(n) = [b:bool][k:int | (b && k >= 0 && k < n) || (~b && k == 0)] @{found=bool(b), at=int(k)}`. `case+ e of | @{found=true,at=x} => … | @{found=false,at=_} => …` dalında derleyici `x < n` kanıtlar (ATS2 ayrık kısıtı çözüyor). Kayıt alanı doğrusal değerse bu olmaz → ATS `opt` çıkış parametresi (`&T? >> opt(T,b)`, `opt_unsome/opt_unnone`) kullan.

Sayılar (F0 → şimdi):

| Ölçü | F0 | Şimdi |
|---|---|---|
| ilk kare `heap_allocs` | 992.060 | 182.577 |
| ilk kare `shape_heap_allocs` (41 shape) | 377.449 | 10.890 |
| ılık boşta kare `heap_allocs` | 18.687 | 0 |
| kaydırma `heap_allocs` p95 | 51.108 | 730 (644'ü shaping) |
| `visual_prepare` (A/B, :5.0) | — | −%35 |
| `doc_layout` | — | −%30 |
| `visual_paint` | — | −%9 … −%18 |

CPU profili: arena ayır/bırak süresi koşunun %40,6'sıydı → %34 ve bunun neredeyse tamamı artık **açılış** (worker font açma, Unicode dosya okuma, tablo büyütme, gömülü font, bidi tabloları).

### 3.3 Otonom tur (2026-11-28, §1.1 kapsamı: §4.0 → F5 → F4) — TAMAM
| Commit | Ne | Ölçüm (`:5.0`) |
|---|---|---|
| `f6ad9e9a` | §4.0: otomatik worker havuzu en çok 4; arama varsayılan sıralı | RSS 303 → 233 MB; `visual_prepare` −%2, `doc_layout` −%2; süreç CPU'su −%28 (benchmark) |
| `48b19a8d`, `c2b5be02`, `874c9a52` | F5: `OtSlotOf` kutusuz, cov 6 GPOS single/cursive bağlı, kapsam aralık probe'u satır içi + sabit başlık tipte | tüm evreler medyan ±%1 |
| `f5-gpos-cov7` dalı | F5 cov 7 (pair/mark bağlama) — ALINMADI | `visual_prepare` +%1,7..1,9 |
| `68f9d041` | F4a: `glyph_metadata_allows_glyph` | `visual_prepare` −%1,4, toplam CPU −%1,1 |
| `d7dd5b46` | PX45 kuralı (büyük kayıt değerle) | başlangıç 411 |
| `a76983d7` | F4b: `GlyphRunMeta` position zincirinde referansla | nötr; PX45 → 379 |
Son profil düz (en sıcak fonksiyon toplamın %1,8'i); arena ayır/bırak %0,1. Sonraki tur için öneri: §4.3 açılış CPU'su (Unicode ayrıştırmayı hızlandırma), F5 cov 7'yi sayaçla inceleme, kalan PX45 yalnız fırsat buldukça.

## 4. Kalanlar (öncelik sırasıyla — duruma göre, bkz. §1 ve kural 9–10)

**Durum (2026-11-28 akşam, Sonnet devretmeli tur sonu):** §4.1 (F5 cov 7 iki kez ölçüldü, alınmadı), §4.2 (F4, PX45 411 → 184), §4.3b (kapsam tekrarı, cmap doğrudan tablo; dar `glyph_position_query` denendi, kazançsız), §4.7 satır içi gömme düzeltildi. Güncel profil düz: üst sıralar `glyph_position_query` 81, `glyph_substitution_step` 81, `push` (`rend_quad_pixels`, köşe itme) 80, `lookup_graph_transition` 73, `glyph_substitution_context` 70, `gpos_mark_matrix_query_n` 62, `glyph_metadata_allows_glyph` 60, `scan_atlas_rows` 59 (yalnız atlas ıskasında raster), `doc_node_kind_at`/`doc_line_of` 48'er (çoğu `draw_nodes_impl` düğüm döngüsü), `stored_nat`/`checked_nat` 34/28 (doğrulama yardımcıları, dağınık); toplam ~5200 örnek → tek fonksiyon ≤ %1,6.
**Karar (2026-11-28 gece, ölçümle):** layout yer tutucu düzeltmesi ve GSUB çalışma alanından sonra `alloc`+`release` CPU'nun ~%1'i, 1–5 örneklik onlarca yere dağılmış; F1 (bölge monadı), F6–F7 ve §4.4 kalanı bu %1'in ancak bir kısmını geri alabilir, maliyetleri büyük → kural 10 (en basit uygun yöntem) gereği KAPALI (kullanıcı onayı, 2026-11-28); yeni bir ölçüm sıcak bir ayırma yolu gösterirse yeniden açılır. §4.3 arena orta boy sınıflar: THP politikası (59509e46) sonrası dokunulmayan sayfalar yerleşik değil (worker atlas denemesi bunu gösterdi: 1 MB'lık atlas RSS'te yoktu) → RSS kazancı belirsiz, ayırıcı değişikliği CPU riski → KAPALI.
Kalan maddeler KOŞULLU (kendi kurallarına göre şu an yapılmıyor): F1/F6/F7 ve §4.4 yalnız ölçülen CPU kazancı varsa (bugün ~0); §4.3 RAM maddeleri (worker atlassız `Font` ~4 MB, arena orta boy sınıflar) yalnız CPU-nötr ve gerekçeli olursa. `draw_nodes_impl` düğüm başına `doc_line_of` artımlı yürüyüşle denendi (`draw_node`/`draw_leaf_styled`'a satır parametresi): `doc_line_of` 48 → 44, toplam gürültü içinde → kazançsız, geri alındı.

Revizyon (2026-11-28, ikinci): sıralama ölçülen CPU kazancına ve "en basit uygun yöntem" ilkesine göre. Arena küçük ayırma/bırakma kalıcı durumda CPU'nun %0,1'i (ölçüldü), bu yüzden yalnız ayırma sayısını düşüren işler (F1, F3 kalanı) geride. Önce paralelliğin gerekçesi ölçülür (4.0): worker başına kopyalarla ilgili kararlar (Unicode verisi, worker `Font`'u, ölçüm tablosu) onun sonucuna bağlı.

### 4.0 Paralellik gerekçe denetimi (kural 10) — YAPILDI (2026-11-28)
Ölçüm (`:5.0`, 11 fiziksel çekirdek; `document_performance` 5./6. argüman = worker sayısı / paralel satır kırma, `ANTHRACITE_WORKERS`/`_PARALLEL_SEARCH` ile `search_performance`; betik scratchpad `par.py`):
- **Satır kırma, 86 KB not:** ilk kare ve kaydırma kareleri tüm yapılandırmalarda aynı; çalıştırma başına CPU ~0,9 s hepsinde. Fark yalnız arka planda (belgenin tamamının sarılması ~0,3 s daha kısa).
- **Satır kırma, 346 KB not:** sıralı 3,63 s / 1,96 s CPU; 1 worker 3,01 s / 1,65 s; 4 worker 2,43 s / 1,38 s, arka plan kare p95 19 ms; 11 worker 2,31 s / 1,42 s, arka plan p95 29 ms (sonuç birleştirme ana iş parçacığını yüklüyor). → paralel satır kırma gerekçeli, ama 4'ün üstü doygun.
- **Arama:** 50 notluk fixture sıralı 2,3 ms (11 worker 0,56 ms); kullanıcının 67 MB / 169 notluk vault'u sıralı **1,8 ms**, 11 worker 4,7 ms (soğuk ilk koşu 6,7 ms'ye karşı 19,4 ms). İkisi de etkileşim bütçesinin çok altında → paralel arama aşırı mühendislik.
Uygulanan (dal `par-audit`): otomatik havuz `AUTO_WORKERS_MAX = 4` (`workers.dats`), arama varsayılan sıralı (`ANTHRACITE_PARALLEL_SEARCH=1` ile açılır; `perf_budget.py` paralel sızıntı kontrolü bunu açıkça ayarlıyor). Sonuç: RSS 303 → 233 MB; A/B `visual_prepare` −%2, `doc_layout` −%2, `visual_paint` +%0,7..0,9; ilk kare aynı; 289/289.
Sonraki: 4 worker'la Unicode paylaşımı ve worker `Font`'u maddelerinin kazancı ~4× küçüldü (her biri ~5 MB) → düşük öncelik.

### 4.1 F5 — GPOS bağlama yeniden tasarımı — KISMEN YAPILDI (2026-11-28)
Ana dala alınan (A/B tüm evreler medyan ±%1, 286/286):
- `OtSlotOf` kutusuz bağımlı kayıt (`@{found,at}`); GPOS sorgularında kutu yok.
- cov 6: `GposSingle`/`GposCursive` kapsamı görüntüye bir kez bağlanır (`ot_coverage_bind`, sorguda tek görüntü karşılaştırması).
- Genel: kapsam aralık probe'u satır içi (`ot_range_at_n` kaydı yok); bağlı kapsam/sınıf tanımında satırlı tablonun başlığı tipte sabit (`(kl == 0 && kr == 0) || h == 4`; sınıf liste 6 / aralık 4) → sorgu sabit ofsetle.
Ana dala ALINMAYAN (karar §1.1: hedef tutmadı, dal `f5-gpos-cov7`): cov 7 (`GposPairs`, `GposMarkMatrix`, `GposMarkLigature` kapsam ve sınıf tanımlarının bağlanması) — ilk hali `visual_prepare` +%4; mark matrix `info` referansla, hedef satırı kutusuz, aralık probe'u satır içi, sabit başlık sonrası hâlâ +%1,7..1,9. Profil: bağlı kapsam araması (`ot_coverage_index_bound` + `range_index` + `gpos_mark_matrix_query_n`) eski bağlanmamış `index_of`'un yaklaşık iki katı örnek alıyor; C çıktısı benzer → çağrı sayısı ya da satır içine alma farkı şüpheli, sayaçla doğrulanmadı. cov 8–10 (GDEF bağlama, sorgu yolunda kopyasızlık) denenmedi.
**Yeniden deneme (2026-11-28):** cov 7 güncel HEAD'e (mark-first sorgu, düz `target_row`, `&GposMarkInfoOf`) aktarıldı, dal `f5-cov7b` (`bb284876`); 288/289 (tek hata worktree'de izlenmeyen `.agents/skills` bağlantısı). A/B iki turda `visual_prepare` +%1,3 (min dahil), `doc_layout` +%0,6..1,1 → hedef yine tutmadı, ana dala alınmadı. Bağlı tanımlayıcılar kaydı büyütüyor; kazanç (sorgu başına tek görüntü denetimi) kopya/erişim maliyetini karşılamıyor. Yol kapandı sayılabilir.
Eski not — sonraki deneme için: sorgu sayısını sayaçla karşılaştır (bağlı/bağlanmamış), `gpos_mark_matrix_target_n` çağrı sıklığı, bağlı sorgunun `.hats` ile çağıranın derleme birimine alınması.

### 4.2 F4 — Referans aktarımı + PX45 — BÜYÜK ÖLÇÜDE TAMAM (2026-11-28; PX45 411 → 184, kalanlar zorunlu giriş kopyaları ya da döndürülen/saklanan kayıtlar)
Yapıldı:
- **F4a:** `glyph_metadata_allows_glyph` — süzgeç yalnız okuduğu iki alanı alır; 11 sıcak çağıran 13 alanlık `GlyphCore`'u kopyalamaz. Profil: süzgeç 147 → 105 örnek, toplam CPU −%1,1; A/B `visual_prepare` −%1,4.
- **PX45** (paranoid, BİLGİ): glif/OpenType/visual modüllerinde büyük kayıt değerle → alarm; sayı yalnız düşer (PX39). Başlangıç **411**: `GlyphRunMeta` 200, `GlyphCore` 53, `OtLayoutInfo` 38, `OtContextInfoOf` 33, `GlyphPosition` 23, `VisualKey` 15, `GposMarkInfoOf` 13, `OtShapeContext` 12, bağlı kapsam/sınıf ~16, `GdefClassMetadata` 6.
- **F4b:** `GlyphRunMeta` position zincirinde (lookup graph, çalışma alanı, schedule, stage) referansla; PX45 411 → 379. A/B nötr: bu zincirde kopya CPU'da ölçülebilir değil → kalan `GlyphRunMeta` imzaları CPU için değil yalnız PX45 sayısı için; düşük öncelik.
Kalan (ölç → değiştir; her adım A/B + profil):
- **F4d yapıldı:** `glyph/position/**` içindeki tüm `meta: GlyphRunMeta` parametreleri `&GlyphRunMeta` (37 dosya; giriş noktalarında `var read: GlyphRunMeta`); PX45 370 → 330. A/B `visual_prepare` ±%0,3, `visual_paint` +%1,4..1,5 ama profilde toplam −%1,7 ve değişen fonksiyonlar karışık (gürültü) → kabul. Kalan 22 PX45 giriş kopyaları (`var`), tutucu tipler değişmeden kalkmaz.
- (eski not) `GlyphRunMeta` zinciri: kuyruk özyinelemeli yürüyüşler (`glyph_position_lookup_graph_walk` → `nested` → `transition` …) her adımda meta'yı değerle geçiriyor; yalnız position katmanında 44 imza. Yöntem: yürüyüş başında `var` ile tutup `&GlyphRunMeta` geçirmek ya da yalnız okunan alanları (`used`, `live`, `head`) geçirmek. Önce sıcak zincirde dene, kazancı ölç.
- `glyph_position_query` her çağrıda ~25 sözcüklük `GlyphView` döndürüyor; çağıranlar (raster/paint/measure) tüm alanları kullanıyor → yerinde ödünç (`@`) gerekir.
- **F4k yapıldı:** `opentype/context/**` `&OtContextInfoOf(m)` / `&OtClassDefBoundOf(n)` (11 dosya; bağımlı tipte giriş bağı `val+ OtContextProgram{m0}{n0}(info0,..)` + `var info: OtContextInfoOf(m0)=info0`); eşleşme zincirinde 3 kopya → 1. PX45 214 → 184. A/B hedef evreler ≤ +%0,8.
- **F4j yapıldı:** `OtShapeContext` (shape plan/measure/fill/selection) ve `GposMarkInfoOf` (mark ligature/matrix ayrıştırma) referansla (12 dosya); PX45 234 → 214. A/B iki kez: hedef evreler nötr. Atlanan: sorgu sıcak yolundaki `slots` (`val+` tablo deseninden okunuyor, lvalue değil), saklanan info'lar. Not: `visual_paint` medyanı bu turdaki tüm A/B'lerde ilgisiz değişikliklerle −%2..+3,3 arası oynuyor (GL/llvmpipe gürültüsü) → paint dışı değişikliklerde karar `visual_prepare`/`font_glyph`/`doc_layout` ile.
- **F4i yapıldı:** `glyph/position/**` salt okunur `core: GlyphCore` → `&GlyphCore` (20 dosya); PX45 240 → 234 (yeni `var core` bağları da sayılıyor). `GlyphPosition` (20) atlandı: hepsi döndürülüyor/saklanıyor ya da çağıran yalnız rvalue veriyor (`cache_get`, `glyph_position_empty()`) → `&` yeni kopya ister, kazanç yok. A/B nötr (`visual_paint` +%0,3/+1,8 tekrarlayan gürültü).
- **F4h yapıldı:** `glyph/run/**` ve `glyph/core/**` `*_work.sats` imzaları `&GlyphRunMeta`/`&GlyphCore` (43 dosya, çağıranlar glyph/* ve native_shape_advances, 6 test sarmalayıcısı); PX45 255 → 240. A/B `font_glyph` −%2..3, diğerleri nötr. Kalan: kaydı döndüren/saklayan yerler (`glyph_expansion_commit`, `glyph_run_append` `next`, `glyph_run_bind`, birleştirme yardımcıları), `GlyphPosition` (20).
- **F4g yapıldı:** `opentype/layout/**` plan zinciri ve `ot_script_select` `&OtLayoutInfo` (20 dosya, 9'u test sarmalayıcısı); PX45 284 → 255. A/B nötr. Kalan: `ot_lookup_span`/`span_bound` (~20 çağıran, ayrıştırıcılar `val info` tutuyor), `OtContextInfoOf` (bağımlı tip; ilk deneme ajanı takıldı, yapılmadı).
- **F4f yapıldı:** `glyph/pass/**` ve `glyph/substitution/**` içinde `GlyphRunMeta`/`GlyphCore` referansla (33 dosya); PX45 330 → 284 (kalan 16'sı bu dizinlerde yerel `var` kopyaları). A/B nötr.
- **F4e yapıldı:** sök-kur → `@` + `fold@`, 18 dosyada 19 yer (position execute'ları, pass single/lookup/alternate, run positions/single/bind, unicode_prepare, expansion_execute, metadata_unicode); A/B nötr. Atlananlar (yerinde yapılamaz): faz indeksi değişenler (`glyph_run_substitute/_position/_freeze`, `glyph_arabic_prepare`, `glyph_position_finish`), depolamayı tüketen/taşıyanlar (`glyph_run_append/_ligate/_multiple/_reserve`, `glyph_pass_reverse/ligation/ligature/multiple`, `glyph_nominal`, `glyph_core_draft`), statik indeksi büyüyenler (`*_append`, `*_stack_growth`).
- ~~`VisualKey`, `GdefClassMetadata`~~ yapıldı (F4c): `visual_projection.dats` iç fonksiyonları `&VisualKey`, `gdef_glyph_kind_n`/`gdef_mark_attachment_n` `&GdefClassMetadata`; PX45 379 → 370; A/B hedef evre medyanları ±%1 içinde (CPU nötr).

### 4.3 Açılış CPU'su ve bellek (yalnız CPU-nötr kısımlar)
Ölçüldü (2026-11-28, `:5.0`): ilk kareye ~110 ms; bu sürede süreç yalnız ~18 ms CPU harcıyor (`plat_open` X/GL %33, ilk kare raster/atlas %33, worker başlangıcı %18). Profilde `large_alloc` %29 görünmesi 11 worker'ın arka planda font/tablo kurmasından; ilk kareyi geciktirmiyor. Asıl sorun bellekti: arena + THP=always ile RSS 686 MB (libc 224 MB) — 32 KiB üstü her blok bir 2 MiB segment alıyor ve THP onu tamamen yerleşik yapıyordu. Yapıldı: span'inin yarısından azını dolduran büyük bloklara `MADV_NOHUGEPAGE` (başlık ilk dokunulmadan önce; `kernel.cats` `anth_k_small_pages`) → benchmark RSS 686 → 354 MB, uygulama 235 → 216 MB; açılış ve kareler nötr.
Kalan (büyük ayırma izi, 2026-11-28: `large_alloc`'a boyut+backtrace kancası, yalnız karalama derlemede): 311 büyük ayırma gerçekte 116 MB ister ama 2 MiB span yuvarlamasıyla 646 MB adres alanı kaplar (ortalama 373 KB istek → 1 segment). Kaynaklar (12 = ana + 11 worker):
- ~~Worker metin ölçüm tabloları~~ yapıldı: `FontTextMetrics` kova ve arena boyutu tip parametresi (`{b,a}`, `BufN(208*b)`, `BufN(a)`); ana oturum 8192 kova + 2 MiB (değişmedi), worker oturumu `font_text_enable_worker` ile 1024 kova + 256 KiB. Ana tabloda kova hash'in kendisi (bölme yok). Benchmark RSS 354 → 300 MB; worker arka plan fazı ve açılış aynı; A/B `doc_layout` +%0,6..1,3 medyan (profilde ölçüm fonksiyonları farkta yok, toplam CPU −%3,9).
- **Unicode veri dosyaları her iş parçacığında yeniden okunuyor** — önce 4.0. Worker'lar kalırsa: ayrıştırılmış `NativeTextAssets` salt okunur (başlangıçtan sonra yazılmıyorsa ve yazılan alanla satır paylaşmıyorsa) kural 9'a göre paylaşılabilir; ama iki iş parçacığının aynı doğrusal değeri okuması ATS2'de yasak `praxi`/`$UN` gerektiriyor → güvenli bir tipli mekanizma tasarlanmadan yapılmaz. Her durumda yapılabilecek: ayrıştırmayı hızlandırmak (dosya boyuyla önceden boyutlandırma, `buf_extend` ikiye katlamasını kaldırma) — worker başına CPU düşer, kopya kalır. Eski not: 34,5 MB okuma (73× `text_file_read_max` ← `ingress_answer`) + normalizasyon 6,8 MB + bidi 3,7 MB + özellik tabloları ~3,3 MB. Paylaşmak `.agents/rules/threading_and_memory_layout.md` kural 2 ile çelişiyor (worker kendi `FontTextSession`'ına sahip) ve iki iş parçacığının aynı doğrusal `NativeTextAssets`'i okuması ATS2'de ancak yasak `praxi`/`$UN` ile ifade edilir → mimari karar, kullanıcıya sorulmalı. Tahmini yerleşik kazanç ~20 MB (okuma tamponları zaten bırakılıyor).
- **Unicode tablolarını programa gömmek — ŞİMDİLİK GEREK YOK (kullanıcı, 2026-11-28; paketleme gündeme gelirse bakılacak).** Tablolar zaten derleme sırasında ikiliye çevriliyor (`cmake/UnicodeData.cmake`: `unicode_compile`, `property_compile`, normalizasyon derleyicisi → `build-verify/unicode18-*.bin`, ~500 KB; yalnız `BidiBrackets.txt`/`BidiMirroring.txt` metin). Kalan yükleme maliyeti çalıştırma başına tüm iş parçacıkları için ~0,7 ms. Gömmenin kazancı: tek dosya dağıtım, sürüm uyumsuzluğu imkânsız, açılışta dosya okuması yok, Ingress'ten geçen dış girdi azalır. Bedeli: gömme mekanizması (üretilmiş C veri dizisi ya da `incbin`/`ld -b binary`), yükleyici ve testlerin (ör. `/missing-native-data`) uyarlanması, veriyi yeniden derlemeden değiştirme esnekliğinin kaybı.
- **Worker `Font`'u** (önce 4.0) 14,6 MB (66×; her biri 1 MB atlas `BufN(FONT_ATLAS_BYTES)` + tablolar; worker çizmez). Seçenek: worker için atlassız hafif font tipi.
  - **Denendi, ALINMADI (2026-11-28):** `atlas: Option_vt(BufN)`, `font_open_worker` (atlas yok, erişimler `worker_atlas` reddi). Ölçüm: tepe RSS 224/225 → 223/224 MB (yalnız ~1 MB: worker atlas sayfalarına hiç dokunulmuyormuş, RSS'te değildi); A/B `visual_prepare` +%0,4..1,0, `doc_layout` +%0,3..0,8 (ana iş parçacığında atlas erişimine dal eklendi). CPU-önce kuralı → geri alındı. Madde kapandı.
- **Arena orta boy bloklar:** 32 KiB–1 MiB arası istekler bütün bir 2 MiB segment alıyor. Seçenek: segment içi 64 KiB sayfalardan orta boy sınıflar (ayırıcı değişikliği, ATS tarafında).
- **Kalan arena/THP farkı (2026-11-28 ölçümü, güncel ikili):** arena RSS 300 MB, libc 188 MB. Denenen ve UYGULANMAYAN seçenekler (karalama derleme, A/B `:5.0`):
  - önceden doldurmayı kapatmak (`INITIAL_COMMIT` 100 MB `MADV_POPULATE_WRITE`): −57 MB ama `visual_prepare` +%5 (ana iş parçacığı ilk dokunuş hataları);
  - bırakılan büyük span gövdesini `MADV_DONTNEED`: −20 MB, yeniden kullanımda tekrar sayfa hatası; `visual_prepare` +%1,9 (worker küçük sayfalarıyla birlikte);
  - worker heap küçük segmentlerine `MADV_NOHUGEPAGE` (`fresh_segment`, `h > 0`): −20 MB, `visual_prepare` nötr, `visual_paint` medyan +%2,2..2,4 (min −%0,7..−4; gürültü sınırında).
  Üçü birlikte 300 → 209 MB. Karar: hız bedeli olmadan yapılabilecek kısım bitti; daha fazlası için önceden doldurmayı yalnız ana heap'in ilk segmentlerine sınırlamak gibi daha ince bir politika gerekir.
- Ölçüm araçları (scratchpad, gerekirse yeniden yaz): ilk kareye süre `ttff.py` (exec → `event=document_frame sample=0`), açılış profili `CPUPROFILESIGNAL=12` ile exec → ilk kare, RSS `/proc/<pid>/status` + `smaps_rollup AnonHugePages`.

- Worker küçük ölçüm tablosu (`b73057b2`, 1024 kova): kural 9 gereği yeniden kontrol et — worker'ların ıska oranı/`background` fazı büyük tabloya göre kötüleşirse büyük tabloya dön (RAM pahasına CPU).

### 4.3b Sıcak nokta kısayolları (profil güdümlü, 2026-11-28)
Yapıldı: normalizasyon bileşim koruması (`08604972`, `visual_prepare` −%1,3..−2,2); GPOS mark-to-base önce işaret kapsamı + hedef satırı kutusuz (`584370c4`, −%0,6..−0,9; `gpos_mark_matrix_query_n` 53 → 29 örnek). Profil artık düz: en sıcak fonksiyon toplamın ~%1,5'i.
Adaylar (her biri tahmini ≤ %1):
- Ölçüm (2026-11-28, F4k sonrası, 8 koşu çağıran profili): `doc_line_of` ~%0,5 (çoğu `doc_compute_foldability`: yükleme ve layout rebuild; kalanı `draw_leaf_styled`, `stamp_y`) → önbellek değmez, atlandı. `sfnt_map_n` ~%1,3: karakter başına 4 sorgu — `font_native_item_covered` üç evrede (span partition_mark, span_shape, span_fill) aynı öğe için tekrar + `glyph_nominal_fill_bytes`. Doğrudan tablo yerine önce öğe başına kapsam sonucunu bir kez hesaplayıp evrelere taşımak daha basit olabilir (font_span modülleri arası tesisat).
  - **Yapıldı:** `font_span_fill` `placed` zaten hesapladığı adayı `font_span_shape_on` ile geçirir; `font_span_shape` aynı öğe için kapsamı yeniden hesaplamaz (3 dosya). A/B `visual_prepare` −%0,6..−1,3. Kalan da yapıldı: partition kesim tablosu kesime aday kodunu (1..7) yazar, `fill` son öğe başına `FontSpanCandidate` dizisine çözer, `placed` onu kullanır (son öğenin adayı ilk kümesininkine eşit: kesim aday değişiminde, kapsam aralık üzerinde VE, yüz sırası sabit). 7 dosya; profil `sfnt_map_n` −9, toplam aynı; A/B `visual_prepare` −%0,7..−1,0; ilk kare ayırma +41 (span başına bir dizi).
- `sfnt_map_n` (cmap ikili arama, karakter başına iki kez: kapsam denetimi + nominal doldurma): U+0000–024F ve U+0600–06FF için yüz yüklenirken doldurulan doğrudan tablo. Tablo ya görüntünün sonuna eklenir (`SfntInfoOf` kanıtlı ofset) ya da çağıranlara geçirilir → çekirdek sfnt tipi değişir.
- **cmap doğrudan tablo — kapsam yolu yapıldı (2026-11-28):** `Font` başına yüz başına `BufN(3392)` (U+0000–024F, U+0600–06FF; 32 bit glif id), kurulumda `sfnt_direct_fill_buf` ile bir kez doldurulur, `swap_*` ile yüzle birlikte değişir; `covered`/`covered_bound` `sfnt_map_direct` kullanır (aralık dışı `sfnt_map_n`'e düşer, sonuç aynı). 8 dosya; profil toplam −%1,2, A/B `visual_prepare` −%0,8..0,9. Nominal yol da yapıldı: `Font`'un aynı tablosu `dir: !BufN(3392)` olarak font_native_*_shape → … → `glyph_nominal_fill_bytes`/`fill`'e geçer (19 dosya; `SfntFace` sarmalayıcıları ve testler geçici tablo kurar). Profil `sfnt_map_n` 26 → 2, toplam −%1,5; A/B `visual_prepare` −%1,4..1,5. `native_shape_text_compose` (yalnız ardışık birleşen işaret çiftleri) bırakıldı.
- `doc_line_of` / `doc_node_kind_at`: satır ikili araması her çağrıda; son isabet önbelleği (ana iş parçacığı) ya da çağıranın elindeki satırı geçirmek.
- `glyph_position_query` (her çağrıda ~25 sözcüklük `GlyphView`), `glyph_substitution_context`.
  - **Denendi, ALINMADI (2026-11-28):** 6 sıcak çağıran (font_run_walk/measure, font_position_select/paint/hit, font_span_runs_access) `GlyphView`'ın ~10 sözcüğünü okuyor; dar `glyph_position_step` (`GlyphStep`/`GlyphPlace`) eklendi ama profil 80 → 89 örnek, toplam +%1,8: depodan `arrayptr_get_at<GlyphCore>` yine tüm çekirdeği kopyalıyor ve yeni kayıt kuruluyor. İkinci deneme: `GlyphStorage` sütunları `array_v`+`ptr` (`GlyphColumn`), alanlar `array_ptr_takeout` ile yerinde okunur, meta `@GlyphRun`+`fold@` (20 dosya): profil 88 → 84 örnek, toplam aynı (5286 → 5295) → kazanç yok, geri alındı. Sonuç: bu sorgunun maliyeti kopyada değil (C derleyicisi zaten kullanılmayan alanları atıyor olmalı); yol kapandı.

### 4.3c Layout tamponu yerinde (2026-11-28) — YAPILDI
Profilde `alloc`+`release` ~%1,6; çağıran `ensure_layout_capacity` ← `doc_layout_store_node_y/height`: `take_layout` her çağrıda yer tutucu `buf_make` kurup `put_layout` onu bırakıyordu (düğüm başına layout geçişinde ~4 ayırma). Artık `@DOC(s)` altında `s.lay` yerinde yazılır, `take_layout`/`put_layout` silindi. İlk kare `heap_allocs` 182.496 → 15.868, `alloc_calls` 85.049 → 2.338 (bütçeler ratchet: 17.000 / 2.600); A/B `doc_layout` −%30, `visual_prepare` +%2,8..3,6 (profil toplamı aynı; net kare süresi belirgin düşük).
Aynı yer tutucu desen `doc_take_regions/hidden`, `doc_anchor_index_take/put`, `doc_media_take/put`'ta da var ama her biri yeniden kurulum başına 1–2 ayırma (düğüm başına değil) ve çağıranlar tampon alınmışken `d` üzerinde başka işlem yapıyor → yerinde yazım çağıran API'lerinin değişmesini ister; değmez, bırakıldı. Kalan ayırma profili (`alloc` 31 / `release` 11 örnek, 8 koşu): açılışta dosya okuma, shaping çalışma alanı (§4.4), bidi/satır belirteci tamponları — her biri 1–5 örnek, dağınık.

### 4.4 Shaping çağrı başı ayırmalar (F3 kalanı; CPU etkisi küçük, düşük öncelik)
**GSUB çalışma alanı yüz başına (2026-11-28) — YAPILDI:** `NativeSubTables` üçüncü alanı `GlyphSubstitutionSlot` (önbellek kurulurken açılır, grafikle bırakılır); `glyph_substitution_schedule_slot` çağrı başında `workspace_reset` + `&w`. İlk kare heap 15.868 → 15.029, shape 10.827 → 9.988, kaydırma p95 725 → 641 (bütçeler düşürüldü); A/B `visual_prepare` −%0,7..0,8. `native_text_metrics_cases` bellek eşitliği: ısınma çağrısı + son denetim `≤` (yeniden yüklemede kalıcı alan bırakılıyor; sızıntı yine yakalanır). GPOS tarafı İNCELENDİ, yapılmadı: çalışma alanı koşu uzunluğuna bağlı (`GlyphPositionCache(n)`, `GlyphPositionParents(n)`, harita `used`); n'i farklı koşuda büyük diziyi yeniden kullanmak cast/praxi ister (yasak) → kapasite ve n indeksi ayrı büyüyen tipler tasarımı gerekir; yalnız limit bağımlı pencere+yığın ~3 ayırma/çağrı (değmez).
Yapıldı (F3a, F3b): `GlyphLinkRef` kutusuz; iç içe lookup başına `glyph_context_arena_reset` kutusu (kaydırma ayırmalarının %28'i) yerinde; `arabic_boundary_of` karakter başına `Some_vt` → düz kayıt; `doc_visual_node_bottom` düz. İlk kare shaping 25.797 → 11.546, kaydırma p95 1.714 → 794.
Kalan (kaydırma izi, 166 shape çağrısı, toplam ~48.800 ayırma; Ek A/B, `trfn.py` gruplaması):
- **Glif çalışma alanları (~%10):** `glyph_substitution_workspace_make` (window + stack + context arena + output + 3 `bufn`) ve `glyph_position_schedule_apply/execute` (window + `glyph_position_lookup_workspace_make` + `glyph_storage_link`/graph map), `glyph_position_finish`, `native_shape_clear_advances`, `checked_43` (`native_shape_positioned`). Çözüm: yüz başına `NativeShapeCache` (`native_shape_substitute.dats`, alanlar `m,sub,pos,face,plans`) içinde kalıcı çalışma alanı; `glyph_substitution_schedule_budget`/`glyph_position_schedule_apply` `&w` alsın, çağrı başında `fit` (gerekirse büyüt) + reset. Sınırlar (`OtContextLimits`) yüz başına sabit, kapasite koşuya bağlı → büyüyen tampon.
- **Metin analizi (~%20):** `text_decode`, `bidi_document_make/line/blank`, `bidi_runs_make/sequence`, `script_items_budget`, `line_tokens_make`, `native_text_analysis_window` (`make_window`, `word_column`). Dikkat: `NativeTextAnalysis` sonucu paragraf önbelleğinde (`VisualParagraph`) saklanıyor; bu buffer'lar geçici değil, sonuç. Yalnız iş tamponları (`make_work_54`, `alloc_47 workspace`) yeniden kullanılabilir; sonuçlar için F1 havuzu gerekir.
- **Normalizasyon (~%6):** `normalization_decompose_range` (`cols_make`, `expand_sized`), `normalization_order`, `normalization_compose` her çağrıda tampon kurar → oturum başına kazıma tamponu.
- **Span (~%5):** `font_span_items_make` (`cut_table`), `font_span_order` (`flag_table`) — span sonucu kalıcı, tablolar geçici.
- **Yüz önbelleği kuruluşu (bir kez):** `native_shape_cache_parse` → `glyph_metadata_build`, GPOS `ot_anchor_cache_read_n` (~5.000) kaydırmada yeni yüz (yedek font) ilk kullanıldığında; çağrı başına değil.
- **Render (F6):** `matom_doc` (`ui_render/math_layout.hats:78`) her matematik atomu için `buf_make`; `mraw_doc` aynı. Kazıma `Buf`'ı `MCtx` ya da çağırandan geçmeli.
Yöntem: her alt adımda iz → düzeltme → `:5.0` doğrulama → bütçe ratchet. Ölçüt: kaydırmada `shape_heap_allocs` p95 ≈ 0.
**Değerlendirme (F3b sonrası):** çağrı başına ~280 ayırma ~60 yere 1–7'şer dağılmış durumda; tek tek kaldırmanın getirisi azaldı (yüz başına pencere tutmak yalnız ~10/çağrı). Kalanların çoğu çağrı ömürlü geçiciler (çalışma alanları, analiz iş tamponları, normalizasyon, span tabloları) → doğru araç 4.5'teki iş bölgesi (F1): shape girişinde bölge açılır/`reset`, bu tamponlar bölgeden alınır. Sonuç olarak saklananlar (`NativeTextAnalysis`, `FontSpanLayout`) bölge dışında kalır. Sök-kur desenleri (`val+ ~GlyphRun(...)` + yeniden kurma, 31 dosyada 37 yer) F4 referans aktarımıyla birlikte ele alınmalı.

Not: kural 9'a uygun çözüm iş parçacığı başına yeniden kullanılan çalışma alanları (her worker kendi kopyası); paylaşılan havuz değil.

### 4.5 F1 — Bölge monadı (düşük öncelik)
Tasarım (plan §1): `absview Region(r)` doğrusal jeton, `RArr(a,r,n)` erişimi `!Region(r)` ister, `region_reset` `Region(r) >> Region(r2) | r2 > r` (eski nesil tip düzeyinde kullanılamaz), `region_close`; ömürler: font / kare / iş (worker başına). Jetonlar kabukta açılır (yeni kapı: ATS024 `region_open` yalnız kabukta, M007). **Dikkat:** ham baytları tipli diziye çevirmek `praxi`/cast gerektirebilir (yasak). Önerilen güvenli yol: eleman tipine göre büyüyen `arrayptr` havuzları (GlyphContextArena deseni) + nesil indeksi; tip kanıtı `Pool(a,r,u)` kullanılan uzunluk indeksiyle. Plan/metin önbelleklerindeki gibi yerinde ödünç (commit `bellek F2d`) ve 4.4'teki yeniden kullanım çoğu ihtiyacı F1 olmadan karşılayabilir; F1'i, kare ve iş ömürlü geçiciler (render buffer'ları, arama satır buffer'ları) için uygula.

Revizyon: ölçülen CPU kazancı ~0; yalnız bir sıcak yolda CPU kazancı ölçülürse ve bölge iş parçacığı başına olursa uygula.

### 4.6 F6–F7 — Render/arama ve font bölgeleri
Render: `heading_top_pad.hats` (düğüm başına 3–4 `buf_make`), `draw_tabrow_impl.hats`, `math_layout.hats`, `embed_*`, `render_memo.hats` (`buffer_clone`). Arama: `src/search/ix_match.dats` satır/aday/isabet buffer'ları, `search_parallel.dats` iş sonuçları. Font bölgesi: OT önbellekleri (F5 SoA ile birlikte).


### 4.7 Küçük açık işler (kapsam dışı ama not)
- glyph/** içinde 204 `~1` nöbetçisi; CFF `cff_call` alt program indeksi lift'i; `glyph_position_lookup_graph_map`'te 6 `airlock_int`.
- `ANTHRACITE_ARENA*` `main`'den önce okunur (Ingress'e alınamaz, tasarım gerek).
- ~~Satır içi eksik gömmenin "[Icerik bulunamadi]" kutusu metnin üstüne biniyor~~ **düzeltildi (2026-11-28, karar A):** `layout_engine.dats` `embed_is_inline` (liste/alıntı/görev önekleri atıldıktan sonra gömme dışında boşluk olmayan kaynak) → satır adımı `rows*lh + extra + hpad`, widget `line_y + rows*lh`'de; blok gömmeler aynı. Test `visual_layout_cases.dats` `inline_embed_case`; `:5.0`'da görsel doğrulandı. Eksik gömme kutusu genişliği artık etiketin ölçülen genişliği + 2×8 px (`draw_missing_embed`, `font_width`).
  - **Analiz (2026-11-28, kod okuma):** kutu `heading_top_pad.hats:86` `draw_missing_embed` (160×24, `box_y = node_y - 4`); `draw_leaf_styled.hats:97` `draw_node_content` önizleme satırındaki her `KEmbed`'i blok widget sayıyor; layout `layout_engine.dats` `line_calc_step` widget'lı önizleme satırına `extra + hpad` veriyor, metin satırlarını (`rows*lh`) saymıyor; `stamp_y` widget'ı yalnız önizleme dışı satırlarda `rows*lh` kaydırıyor → aynı satırdaki `KText` ile çakışıyor. Bulunan gömme ve satır içi resimde de aynı (`col_side` opak kutu).
  - Düzeltme: satır adımı `rows*lh + extra`, `stamp_y` widget'ı `rows*lh` kaydırır, boyama/isabet (`node_covering_m`) ve seçim damgalı y'yi izler; görsel (sarmalı) yol `visual_layout_prepare` de aynı. Test yeri: `tests/workspace/visual_layout_cases.dats` (`embed_fixture_fill`).
  - **KULLANICI KARARI (2026-11-28): Öneri A.** "satır içi gömme" tanımı. Öneri A: gömme aralığı dışında, liste/alıntı önekleri atıldıktan sonra boşluk olmayan kaynak içeren satır. Öneri B: aynı paragrafta `KText` kardeşi olan her gömme. (`- ![[x]]`, girintili ve alıntı satırları blok sayılmalı.)
- Hebrew/Devanagari yedek yazı yüzü yok; emoji ten tonu kutu.
- `rend_flush` bir ölçümde en iyi koşuda +%2–3 göründü (GL; değişikliklerle ilgisiz görünüyor) — tekrar ölç.


## 5. Dallar ve worktree'ler
- Ana: `ats2-purity-gate`. Birleşmiş geliştirme dalları ve worktree'leri silindi (2026-11-25).
- Bekleyen kaynak dallar: `wave8-cov` (`ad12e006`, GPOS cov 6–10), `wave8-perf` (bind düz kayıt denemesi), `wave8b`; `worktree-agent-ad1be6b297b099b17` (birleşmemiş, commit edilmemiş değişiklik var), `worktree-agent-a45e4a4e292dac06e` (birleşmiş ama worktree'de commit edilmemiş 34 değişiklik). Kullanıcı dalları: `master`, `v2`, `ats2-kernel-parallel`, `dev/elegant-antonelli-eb426a`.
- `.claude/worktrees/` altındaki günlük dosyaları geliştirme için tutulur (git'e girmez, silme).
- Karalama worktree'leri gerektiğinde scratchpad'de yeniden kurulur (`git worktree add --detach`).

---

## Ek A — Ayırma yeri izi (yalnız karalama derlemede; ASLA commit etme)
Ayrı bir worktree'de HEAD'e uygula, Release + `-g` derle, `:5.0`'da çalıştır:
```
git worktree add --detach <tr> HEAD && cp -r fonts <tr>/ && cd <tr> && git apply <bu-yama>
mkdir build && cd build && nix-shell ../shell.nix --run 'cmake .. -DCMAKE_BUILD_TYPE=Release >/dev/null && make -j16 document_performance'
DISPLAY=:5.0 ANTH_TRACE_OUT=<trace.txt> ./document_performance <fx>/vault <fx>/heavy.md read wheel
```
Etiketler: 2 = ilk kare, 3 = ılık boşta, 5 = kaydırma. Satır: `etiket pc0..pc11` + sonda `MAP` (/proc/self/maps). `pc0` = kanca adresi; Release+LTO kancayı ayıran fonksiyona inline ettiği için `addr2line -i pc0` ayıran fonksiyonu ve inline zincirini verir (atlama 1; 3 yanlıştı, iki seviye kaybettiriyordu).
```diff
--- a/CMakeLists.txt
+++ b/CMakeLists.txt
-set(CMAKE_C_FLAGS_RELEASE "-O2 -flto=thin -march=native -funroll-loops -fomit-frame-pointer -fvectorize -fslp-vectorize -DNDEBUG" CACHE STRING "" FORCE)
+set(CMAKE_C_FLAGS_RELEASE "-O2 -flto=thin -march=native -funroll-loops -fno-omit-frame-pointer -fvectorize -fslp-vectorize -DNDEBUG -g" CACHE STRING "" FORCE)
--- a/src/core_runtime/kernel/arena.dats
+++ b/src/core_runtime/kernel/arena.dats
-fun count_alloc(): void = if arena_counting() <> 0 then performance_note(PERF_HEAP_ALLOCS, 1) else ()
+extern fun anth_tr_alloc(): void = "mac#anth_tr_alloc"
+fun count_alloc(): void = if arena_counting() <> 0 then let val () = anth_tr_alloc() in performance_note(PERF_HEAP_ALLOCS, 1) end else ()
--- a/src/core_runtime/kernel/kernel.cats   (dosya sonuna ekle)
+#ifndef ANTH_TR_GUARD
+#define ANTH_TR_GUARD
+#include <execinfo.h>
+#include <stdio.h>
+#include <stdlib.h>
+#define ANTH_TR_MAX (1<<21)
+static void *anth_tr_buf[ANTH_TR_MAX][12]; static int anth_tr_tag[ANTH_TR_MAX]; static int anth_tr_n = 0; static int anth_tr_reg = 0;
+static void anth_tr_dump(void) { FILE *f = fopen(getenv("ANTH_TRACE_OUT"), "w"); if (!f) return;
+  for (int i = 0; i < anth_tr_n; ++i) { fprintf(f, "%d", anth_tr_tag[i]); for (int j = 0; j < 12; ++j) fprintf(f, " %p", anth_tr_buf[i][j]); fprintf(f, "\n"); } FILE *m = fopen("/proc/self/maps", "r"); if (m) { char line[512]; while (fgets(line, sizeof line, m)) fprintf(f, "MAP %s", line); fclose(m); } fclose(f); }
+static inline void anth_tr_alloc(void) { int t = anth_root_sample_tag; if (!getenv("ANTH_TRACE_OUT")) return;
+  if (!anth_tr_reg) { anth_tr_reg = 1; atexit(anth_tr_dump); }
+  if ((t == 3 || t == 5 || t == 2) && anth_tr_n < ANTH_TR_MAX) { void *fr[15]; int k = backtrace(fr, 15); int i = anth_tr_n++; anth_tr_tag[i] = t;
+    for (int j = 0; j < 12; ++j) anth_tr_buf[i][j] = (j + 1 < k) ? fr[j + 1] : 0; } }
+#endif
```

## Ek B — İzi kaynak satırına çevirme
```python
# python3 trline.py <trace.txt> <binary> <etiketler,virgüllü> <ilk N>
import sys,collections,subprocess
tr,B,tag,top=sys.argv[1],sys.argv[2],sys.argv[3],int(sys.argv[4])
base=None; rows=[]
for l in open(tr):
    if l.startswith('MAP '):
        p=l[4:].split()
        if len(p)>=6 and p[5]==B and p[2]=='00000000' and base is None: base=int(p[0].split('-')[0],16)
    else: rows.append(l.split())
c=collections.Counter(r[1] for r in rows if r[0] in tag.split(','))   # r[1]: LTO kancayı ayıran fonksiyona inline eder; -i zinciri onu gösterir
for a,n in c.most_common(top):
    r=subprocess.run(['addr2line','-f','-i','-e',B,hex(int(a,16)-base-1)],capture_output=True,text=True).stdout.split('\n')
    print(n,' <- '.join(f"{r[i].split('__')[-1][:36]}@{r[i+1].split('/')[-1]}" for i in range(0,len(r)-1,2)))
```
(`_dats.c` satırına bakıp hangi ATS fonksiyonunu çağırdığını oku: `sed -n 'L-6,Lp' build/<dosya>_dats.c`.)

## Ek C — `:5.0` ekran görüntüsü (XGetImage, ctypes)
Taban ve yeni ikiliyi aynı yapılandırma kopyasıyla sırayla aç, ~9 sn sonra kök pencerenin ham baytlarını al, `cmp` ile karşılaştır (aynı sha = piksel aynı). Taban için `<base>/build`'de `make anthracite`; her ikili kendi worktree kökünden çalışır (`fonts/`).
```
S=<scratchpad>; L=<libX11.so.6 yolu: ldd build-verify/anthracite | grep X11>
shoot() { rm -rf $S/conf_run && cp -r $S/conf $S/conf_run && rm -f $S/conf_run/instance.lock; cd $1
  ANTHRACITE_CONFIG_DIR=$S/conf_run DISPLAY=:5.0 timeout 14 $2 > $S/$3.log 2>&1 & sleep 9
  DISPLAY=:5.0 ANTH_LIBX11=$L python3 $S/shot.py $S/$3.raw; wait; }
shoot <base> <base>/build/anthracite base; shoot <repo> <repo>/build-verify/anthracite new; cmp $S/base.raw $S/new.raw && echo PIXEL_SAME
```
`$S/conf` = `~/.config/anthracite` kopyası (yalnız okunur). `shot.py`:
```python
# python3 shot.py <out.raw>  -- DISPLAY=:5.0 root window raw BGRA bytes (for cmp/hash)
import ctypes,ctypes.util,os,sys,hashlib
assert os.environ.get("DISPLAY")==":5.0", "only :5.0"
X=ctypes.CDLL(os.environ.get("ANTH_LIBX11") or ctypes.util.find_library("X11"))
X.XOpenDisplay.restype=ctypes.c_void_p; X.XDefaultRootWindow.restype=ctypes.c_ulong
X.XDefaultRootWindow.argtypes=[ctypes.c_void_p]
X.XGetImage.restype=ctypes.c_void_p
X.XGetImage.argtypes=[ctypes.c_void_p,ctypes.c_ulong,ctypes.c_int,ctypes.c_int,ctypes.c_uint,ctypes.c_uint,ctypes.c_ulong,ctypes.c_int]
X.XDisplayWidth.argtypes=[ctypes.c_void_p,ctypes.c_int]; X.XDisplayHeight.argtypes=[ctypes.c_void_p,ctypes.c_int]
d=X.XOpenDisplay(None); assert d
w,h=X.XDisplayWidth(d,0),X.XDisplayHeight(d,0)
img=X.XGetImage(d,X.XDefaultRootWindow(d),0,0,w,h,0xFFFFFFFF,2)
class XImage(ctypes.Structure):
    _fields_=[("width",ctypes.c_int),("height",ctypes.c_int),("xoffset",ctypes.c_int),("format",ctypes.c_int),("data",ctypes.c_void_p),
              ("byte_order",ctypes.c_int),("bitmap_unit",ctypes.c_int),("bitmap_bit_order",ctypes.c_int),("bitmap_pad",ctypes.c_int),
              ("depth",ctypes.c_int),("bytes_per_line",ctypes.c_int),("bits_per_pixel",ctypes.c_int)]
im=XImage.from_address(img)
raw=ctypes.string_at(im.data,im.bytes_per_line*im.height)
open(sys.argv[1],"wb").write(raw)
print(w,h,hashlib.sha256(raw).hexdigest()[:16])
```
