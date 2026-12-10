# Açık hatalar ve sonraki işler

Bu listede yalnız açık sorunlar tutulur. Çözülen maddeler listeden çıkarılır;
kanıtları, düzeltmeleri ve test kayıtları Git geçmişinden erişilebilir.
Son kullanılan kimlik BUG-050'dir; yeni bulgular BUG-051'den devam eder.
Listeden çıkarılmış numaralar yeniden kullanılmaz.

Bu liste keyfî girdilerde hatasızlık garantisi değildir.

## BUG-038: Olay döngüsü 2^28 karede süreci durduruyor

- **Kanıt:** `event_loop.dats` `frame_with_fuel`, oturum döngüsünü
  `MAX_REC_FUEL` (268435456) yakıtıyla sınırlıyordu; yakıt bitince
  `frame_fuel_exhausted` → `anth_die_void` ile abort.
- **Etki:** Her olay veya kare bir birim harcar. Sürekli fare hareketi gibi
  girdilerde (saniyede binlerce olay) uzun bir oturum, günler içinde
  `event=recursion_fuel status=failed` ile çöker.
- **Düzeltme:** Döngü yakıtsız kuyruk çağrısı `frame_loop` oldu ve
  `[[nonterminating]]` listesine girdi.

## BUG-039: Zayıf işçi kancası işi sonuç olarak döndürüyordu

- **Kanıt:** `kernel.cats` içindeki zayıf varsayılan
  `anth_worker_run_wrap(context, job) { return job; }`, ATS iş yürütücüsü
  bağlanmamış bir yürütücüde `WrapJob` kutusunu `WrapResult` olarak sonuç
  halkasına koyuyordu. Bu bir tip karışıklığı ve bellek bozulması demekti.
  Tür sabiti C makrolarında (`anth_k_submit_wrap` = 0) tutuluyordu ve ATS tipine
  bağlı değildi.
- **Düzeltme:** Tür artık `WorkerJob(k)` / `WorkerResult(k)` statik indeksidir
  (`ui_workspace/workers/worker_jobs.sats`). Tek bir `anth_worker_run` kancası
  vardır; zayıf varsayılan `event=worker_run status=failed` ile abort eder.

## BUG-040: Dolu tamponda C dizesi sonlandırılmıyordu

- **Kanıt:** `buffer_c_string`, NUL'u `buf_set(b, len, 0)` ile yazıyordu.
  `len = capacity` olduğunda `buf_set` yazmayı sessizce atlıyordu. Dize C'ye
  sonlandırıcısız gidiyor ve `strlen`/`fopen` tahsisin ötesini okuyabiliyordu.
- **Düzeltme:** `Buf` artık `n + 1` bayt tutuyor. Yedek bayt sıfırdır ve hiçbir
  zaman yazılmaz (her yazma kapasiteye karşı denetlenir).

## BUG-041: Yerleşmemiş düğümün yüksekliği tampon dışından okunuyordu

- **Kanıt:** `layout_node_height` ve `layout_node_y`, son yerleşimden sonra
  eklenen düğümler için kaydı olmayan bir ofsetten okuyordu
  (`anchor_contracts`, `doc_insert` → `save_node_flds1`). Değer sessizce 0 dönüyordu.
- **Düzeltme:** Kaydı olmayan düğüm için açık `node_stored` denetimi var;
  yükseklik ve y, bir sonraki yerleşime kadar 0'dır.

## BUG-042: Eşleşmeyen satırda arama `-1` indisinden okuyordu

- **Kanıt:** `ix_match.dats` `get_col_offset`, `first_pos = ~1` iken
  `buf_get32(omap, -1)` çağırıyordu (`graphics_selftest`).
- **Düzeltme:** `first_pos >= 0` denetimi eklendi. (`ix_match.dats` sonradan kaldırıldı.)

Sessiz sınır dışı erişim politikası kaldırıldı; ardından dinamik ofsetli
erişimcilerin (`buf_get`/`buf_set`/`buf_get32`/`buf_set32`/`buf_set_f32`/
`buf_get_or_zero`) tamamı silindi. Bayt ve sözcük erişimi artık yalnız `BufN`
(kanıtlı ofset) veya toplam tarama ilkelleriyle (`buf_peek`, `buf_range_eq`,
`buf_find_byte`...) yapılır; sınır dışı bir indeks derlenmez.

## BUG-043: `graphics_selftest` pano denetiminde aralıklı `clip=0`

- **Kanıt:** Tam CTest koşusunda bir kez `budget ... clip=0` ve
  `event=selftest status=failed` görüldü. Tek başına tekrar koşulduğunda geçti.
- **Neden:** `clipboard_selftest` bekleme bütçesini olay sayısıyla (40 tur)
  tutuyordu. Pencereye gelen ilgisiz her olay (fare hareketi, expose, odak) bir tur
  harcıyordu ve gerçek bir masaüstünde cevap gelmeden bütçe bitebiliyordu. Ayrıca
  `SelectionClear` (sahipliğin başka istemciye geçmesi) ATS olay tipinde yoktu;
  reddedilen dönüşüm de sessizce 0 bayt sayılıyordu.
- **Düzeltme:** Bekleme, deneme başına 2 saniyelik son tarihe bağlandı.
  Sonuç `ClipOutcome` (`received` / `refused` / `lost` / `timed_out`) olarak
  `event=clipboard_selftest attempt=… outcome=…` biçiminde raporlanıyor.
  `EvSelClear` olayı eklendi. Sahiplik `plat_owns` (XGetSelectionOwner) ile
  doğrulanıyor; `lost` ve `refused` durumlarında 3 deneme yapılıyor.
  20 ardışık koşunun 20'si ilk denemede `received` verdi.

## BUG-044: Katlama ofsetleri yanlış sözcük indisine yazılıyordu

- **Kanıt:** `fold_add` (`fold_has.hats`) 32 bit ofseti `s.folds` içine bayt
  uzunluğunun kendisini sözcük indisi alarak (`len`) yazıyordu; `fold_get`/`fold_set` ise sözcük `4*idx` adresliyordu. Girdi k bayt
  16k'ye düşerken yalnızca 4k+4 bayt ayrılıyordu. Okuma ve yazma birbiriyle
  uyuştuğu için gizli kalıyordu. Fiziksel kapasite (ikiye katlanarak büyür)
  yetmediğinde sıkı erişimci `event=buf_bounds` / `airlock_word` başarısızlığıyla
  süreci durduruyordu (çok sayıda katlaması olan belge).
- **Düzeltme:** Girdi k her yerde sözcük k'dır: `fold_add` sözcük `len/4`
  yazar, `fold_get`/`fold_set` sözcük `idx` kullanır. `folds` tamponu başka
  yerde doğrudan okunmuyor (`d_folds_trunc`/`d_folds_clear` yalnızca uzunluğu
  değiştirir) ve diske yazılmıyor; kalıcı biçim değişmedi.
- **Test:** `fold_many_contracts` (2000 katlama ekler, `fold_has`, silme,
  `folds_apply_edit` ile kaydırma, `mem_live` dengesi).

## BUG-045: Arena yığın `owner_slot` alanı atomik olmayan yarıştı

- **Kanıt:** `build-tsan` (`-DANTHRACITE_TSAN=ON`) altında
  `kernel_stress_arena` ThreadSanitizer `data race` bildirdi:
  `anth_k_heap_owner_slot` (okuma, serbest bırakan iş parçacığı) ile
  `anth_k_heap_set_owner_slot` (yazma, `claim_slot` içinden) aynı `int` üzerinde.
- **Neden:** `AnthHeapRoot.owner_slot` düz `int` idi. Yığının sahibi onu ilk
  istatistik satırını talep ettiğinde (ve yığını devralan yeni iş parçacığı
  tekrar) yazar; başka iş parçacıkları bir bloğu uzaktan serbest bırakırken
  `foreign_slot` ile eşzamanlı okur. Bu, C11'de tanımsız davranıştır. Değer yalnız
  bir istatistik etiketidir; eski değeri okumak canlı bayt hesabını geçici olarak
  yanlış satıra yazabilirdi.
- **Düzeltme:** Alan `_Atomic int` oldu, okuma ve yazma
  `memory_order_relaxed` ile yapılır (`kernel.cats`). Başka veri bu alan
  üzerinden yayımlanmadığı için daha güçlü sıralama gerekmez.
- **Test:** `kernel_stress_arena` (`tests/runtime/kernel_stress_contracts.c arena`,
  etiket `tsan`): sekiz iş parçacığı, altı tur, posta kutusu ile bloklar başka
  iş parçacığınca serbest bırakılır; düzeltmeden önce TSan uyarısı verir.

## BUG-046: BMP başlık okuyucusu `hdr_le32` üst baytı >= 0x80 olan alanlarda süreci durduruyordu

- **Kanıt:** İşaretli `int` aritmetiği taşma denetimli hale geldikten sonra
  (`checked_int.cats`, `airlock.cats`) üst-baytı 0x80 veya büyük her 32 bitlik
  BMP başlık alanı `event=int_overflow status=failed` ile süreci durduruyordu.
  Negatif yükseklik (yukarıdan aşağıya BMP) bu yüzden her zaman çöküş demekti.
- **Neden:** `hdr_le32` dört baytı `b3 * 2^24 + ...` olarak topluyordu; üst bayt
  >= 0x80 ise toplam `int` aralığının dışına çıkıyordu. Eski sarmalayan
  aritmetikte işaretli değer kazara doğru çıkıyordu.
- **Düzeltme:** `ats2-purity-gate` dalında başka bir etmen tarafından yapıldı:
  alan işaretli olarak okunur (üst bayt >= 0x80 ise `v - 2^32`). Aynı turda
  ilgili taşma korumaları eklendi: `lnot3`, piksel ofseti, `iabs(INT_MIN)`, PNG
  `be32` üst sınırı, `png_raw_init` ve `png_expand_buf` boyut denetimleri.
- **Test:** `tests/workspace/workspace_contracts.dats` (görüntü kipi) içinde
  bozuk/negatif yükseklikli BMP sınaması.

## BUG-047: Kötü niyetli JPEG katsayı akışı çözücü aritmetiğini taşırıp editörü durduruyordu

- **Kanıt:** `tests/fixtures/jpeg/reject/overflow_*.jpg` (üretici:
  `tests/fixtures/jpeg/gen_overflow_rejects.py`) düzeltmeden önce
  `image_oracle_contracts reject` altında `event=int_overflow` ile süreci
  durduruyordu: `op=mul a=1958980 b=2217` (IDCT çift/tek kelebeği, tek blokta
  63 AC katsayısı +32767), `op=mul b=4096` ve `b=4816` (aşamalı DC/AC, `Al=13`),
  `op=mul b=4` (DC kısayolu), `op=add a=2147385345` (DQT=65535 ile).
- **Neden:** Entropi kodlu veriden gelen değerler (DC farkları birikimi,
  `extend_receive` çıktısı, ardışık-yaklaşım kaydırması `<< Al`, yenileme
  toplamları, nicemleme çarpımı) aralık denetimi görmeden `imul`/`iadd` ve
  IDCT'ye giriyordu. Geçerli 8 bit JPEG'lerde bu değerler küçüktür, bu yüzden
  stb ile birebir sonuçlar gizliyordu. Kötü niyetli girdi hizmet reddi demekti.
- **Düzeltme:** Akıştan girişte iki sınır: nicemlenmiş katsayı
  `|c| <= JPG_COEF_MAX = 32767` (16 bit işaretli; DC tahmini, `<< Al` sonrası ve
  yenileme sonrası), nicemleme sonrası katsayı `|c*dq| <= JPG_DEQ_MAX = 2048`
  (`deq_in_range` çarpımı oluşturmadan `|c| <= 2048/dq` ile sınar). Aralık dışı
  görüntü yumuşatılmadan reddedilir (çözücünün mevcut başarısızlık yolu, görüntü
  yok). 2048: 8 bit blokta `|F| <= 1024` + nicemleme hatası; üst sınır IDCT'den
  gelir: kelebek çıktılarının mutlak katsayı toplamı 30610, sütun geçişi
  `|v| <= 30610*B/1024 + 1`, satır geçişi `30610*|v| + 2^24 < 2^31` en çok
  `B = 2328` için sağlanır; 2048 için 1.89e9. Aşamalı yenilemede sınırı aşmış
  katsayı bir daha büyütülmez (yapışkan sınır, tekrarlı SOS ile `INT_MAX`a
  yürünemez) ve görüntü sonundaki nicemleme tarafından reddedilir. Geçerli
  görüntüler stb ile birebir aynı kalır (oracle testleri).
- **Test:** `jpeg_reject_overflow_*` (altı sahte dosya: DC birikimi + DQT 65535,
  63 AC +32767, DQT 65535 AC, aşamalı DC `Al=13`, aşamalı DC nicemleme 255,
  aşamalı AC `Al=13`); düzeltmeden önce hepsi süreci durduruyordu.

## BUG-048: Bağlam menüsündeki "Kes" metni silmiyordu

- **Kanıt:** `context_menu_actions.hats` `exec_cut` seçimi panoya kopyalayıp
  `tabs_cmd(ts, idx, CMD_CUT)` çağırıyordu; `touch_doc.hats` (`run_motion_cmd`,
  `run_edit_cmd`) `CMD_CUT` için bir dal içermiyordu, belge değişmiyordu.
  Klavyedeki Ctrl+X `apply_key_cut` ile `CMD_DELETE_SELECTION` kullandığından
  seçimi siliyordu; yalnız menü yolu etkileniyordu. Uygulamada (Xephyr `:5`)
  doğrulandı: ilk satır seçilip menüden "Kes" seçildiğinde kaydedilen dosya
  değişmedi, pano ise satırı tutuyordu.
- **Etki:** Menüden kesilen metin belgede kalıyordu (kopya gibi davranıyordu).
- **Düzeltme:** `run_edit_cmd` `CMD_CUT`'u `CMD_DELETE_SELECTION` gibi seçimi
  silme olarak çalıştırır; `cmd_caret_effect` `CMD_CUT` için imleç takibi ister.
  Menüdeki "Kes" artık Ctrl+X ile aynıdır: kopyalar, seçimi tek geri alma
  adımıyla siler, belgeyi düzenlenmiş işaretler; seçim yoksa belge değişmez.
- **Test:** `workspace_document_contracts` (menüden kesme: seçim silinir, pano
  onu tutar, geri alma geri getirir, yineleme yeniden siler; seçimsiz durum) ve
  `caret_follow_contracts` (kesme düzenleme türü); düzeltmeden önce ikisi de
  başarısızdı.

## BUG-049: `buf_append_at` kaynak aralığını denetlemeden kopyalıyordu

- **Kanıt:** `mem.dats` `buf_append_at(dst, src, st, n)` yalnız `n > 0`'a bakıp
  `mem_ptr_at(buf_ptr(src), cap, st)` (C `anth_ptr_at`: yalnız `0 <= st < cap`)
  ile `buf_append` → `memcpy` çağırıyordu. `st + n <= cap` hiç sınanmıyordu:
  `st + n > cap` tahsisin ötesini okuyordu; geçersiz `st` (`< 0` ya da `>= cap`)
  `memcpy(…, NULL, n)` demekti. `buf_append_at_contracts` düzeltmeden önce
  Release'te `one_past_capacity` (16 baytlık kaynakta `[12, 17)`: yedek NUL baytı
  kopyalandı, uzunluk 7) ve `past_capacity` (`[10, 74)`, 33 baytlık tahsiste:
  uzunluk 66) ile başarısız oluyor, `start_past_capacity` (`st = cap`) ile
  `SIGSEGV` veriyordu; `ANTHRACITE_SANITIZERS=ON` derlemesinde `past_capacity`
  `AddressSanitizer: heap-buffer-overflow ... READ of size 64 ... 0 bytes after
  33-byte region` ile durdu.
- **Etki:** Bugünkü çağrı yerlerinin (`src/`, `tools/`, `tests/`) hepsinde aralık
  ya kaynağın uzunluğundan türetiliyor ya da iç bir tablo değişmeziyle (yol
  kataloğu, sarma/arama iş kayıtları, satır başları) korunuyor; dış girdiden
  (PNG yığın uzunluğu, inotify adı, vault yolu) gelen aralıklar çağıran tarafta
  uzunluğa karşı sınanıyor. Gerçek girdiyle tetiklenen bir yol bulunmadı; hata
  bir sözleşme açığıydı: bir değişmezin bozulması sessiz bellek okumasına
  dönüşürdü.
- **Düzeltme:** Aralık `fit` ile kaynağın kapasitesine karşı bir kez ayrıştırılır
  (`o + k <= cap` statik olgu); işaretçi `arrayptr`'den alınır, `mem_ptr_at`
  kullanılmaz. Uymayan aralık (`st < 0`, `n < 0`, `n > cap - st`) hiçbir şey
  kopyalamaz, hedef değişmez ve `event=buf_append_at status=rejected
  reason=negative_start|negative_count|past_capacity ... fallback=nothing_copied`
  yazılır; `n = 0` her `st` için sessiz no-op'tur. Sınır uzunluk değil kapasitedir:
  `tools/script/script_extensions_write.dats` sözcük tablosunu (`word_put` →
  `bufn_set32`, uzunluk 0) `[0, 16 * count)` aralığıyla kopyalıyor (derlemede
  `count=3360 length=0 capacity=4096`); uzunluk sınırı bu geçerli çağrıyı
  reddederdi. Uzunluk ile kapasite arasındaki baytlar başlatılmamış değildir
  (`make_pos`/`resize_pos` sıfırlar).
- **Test:** `buf_append_at_contracts` (`tests/memory/buf_append_at_contracts.dats`;
  arena kapalı, her `Buf` ayrı libc bloğu): geçerli aralıklar (uzunluk içinde,
  uzunluk ötesi kapasite içinde), boş aralıklar, reddedilenler (negatif sayı,
  yedek bayta taşan, kapasite ötesi, `st = cap`, negatif başlangıç); hedefin
  uzunluğu ve baytları ile ret günlükleri sınanır.

## BUG-050: Boş bir işçi sonucu uygulaması görsel düğüm indeksini düşürüyordu

- **Kanıt:** `edit_wrap_contracts` aralıklı kalıyordu (`seed=90001 parallel=1 workers=8
  jitter=1`: `event=edit_wrap_layout_mismatch lines=161`, ardından
  `event=edit_wrap_failure step=42 op=10`; TSan uyarısı yok, HEAD'de de vardı).
  `visual_wrap_apply` toplanan işçi sonuçlarından hiçbiri hâlâ bekleyen bir satıra düşmese bile
  (ana iş parçacığı o satırları band yerleşiminde kendisi şekillendirmişti) satır tablosunu yeni
  bir tampona kopyalıyor ve `count=0` dönüyordu. Görsel düğüm indeksi (`doc_visual_index`) satır
  verisinin kuyruğunda durur ve yeni tampona geçmez; `background_parallel` satırları yalnız
  `count > 0` ise işaretlediğinden sonraki `doc_layout_mode` önbellekte eşleşip indeksi yeniden
  kurmuyordu. İndeks bir sonraki işaretli düzenlemeye ya da tam yerleşime kadar yoktu
  (`doc_visual_node_bottom` `found=false`).
- **Etki:** `first_vis_node` (`sel_lines.hats` `find_first_vis_m`) indeks yokken düğümün
  `y + height`'ına düşer; satır içi düğümlerin (`Text`, `y=0 height=0`) ve kapsayıcıların
  alt sınırı düğüm sırasında monoton değildir, ikili arama doğru düğümün ötesinden başlayabilir
  ve `draw_nodes_impl` görünür alanın üstündeki blokları çizmez. `layout_golden` geometrisi
  üzerinde aynı arama 39332 kaydırma değerinin 30014'ünde indeksli aramadan daha sonraki bir
  düğüm seçti (ör. `paragraf_liste` 40 px okuma, kaydırma 1..57: ilk paragraf yerine liste).
  Ekranda gözlenmedi. Yalnız işçili arka plan sarmasında (büyük belge) olur; son bekleyen
  satırlar bandda şekillenmişse indeks düzenlemeye kadar kayıp kalır.
- **Düzeltme:** `VisualShaped` sonuç satırlarını eklendikleri sırayla tutar;
  `visual_wrap_apply` önce bunlardan biri belgenin bekleyen bir satırına düşüyor mu diye bakar
  (sonuç satırı başına O(1), satır okumaz) ve düşmüyorsa tabloyu hiç kurmadan döner (boş
  uygulamada tam tablo kopyası da kalktı). Değişmez: bir splice tabloyu yalnız `count > 0` iken
  yeniden kurar, çağıran da o zaman satırları işaretler (`VisualWrapped`,
  `visual_layout.sats`). `visual_wrap_lines` (ana iş parçacığı) bu yoldan etkilenmiyordu:
  tabloyu yalnız aralıkta bekleyen satır varken kurar ve ilki her zaman seçilir (tablo dolsa da
  sayılır), yani yeniden kurulum hep `count >= 1` döner.
- **Test:** `wrap_apply_index_contracts` (ekran gerekmez; satırlar `layout_golden` gibi kurulur):
  aynı satırların sonuçları ikinci kez uygulanınca indeks kalmalı ve bütün düğüm alt sınırları
  taze tam yerleşimle aynı olmalı; kalan satırlar uygulanınca işaretli yerleşim indeksi yeniden
  kurmalı. Düzeltmeden önce dört notun her iki kipinde `reason=index_lost` ve
  `reason=bottom_differs node=0` ile başarısızdı. `edit_wrap_contracts` uyuşmazlıkta farklı
  bileşeni ve ilk farklı satır/düğümü (`event=edit_wrap_layout_part`) yazar; sürücü bütün
  `event=edit_wrap_*` satırlarını basar. Aralıklı hata (`seed=90001 parallel=1 workers=8 jitter=1`, 100'er
  koşu): 4 çekirdek (`taskset -c 0-3`) + aynı çekirdeklerde 2 `yes` yükü, 2 koşu eşzamanlı:
  önce 2/100, sonra 0/100; 8 çekirdek (`taskset -c 0-7`), yük yok, tek koşu: önce 9/100
  (hepsi `step=42 op=10`), sonra 0/100.
