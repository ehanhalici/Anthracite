# Açık hatalar ve sonraki işler

Bu listede yalnız açık sorunlar tutulur. Çözülen maddeler listeden çıkarılır;
kanıtları, düzeltmeleri ve test kayıtları Git geçmişinden erişilebilir.
Son kullanılan kimlik BUG-044'tür; yeni bulgular BUG-045'ten devam eder.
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
- **Düzeltme:** `first_pos >= 0` denetimi eklendi.

Sessiz sınır dışı erişim politikası kaldırıldı: `buf_get`/`buf_set`/`buf_get32`/
`buf_set32`/`buf_set_f32` ihlalde `event=buf_bounds status=failed` ile durur
(`buf_bounds_abort` testi). Güvenilmeyen dosya ayrıştırıcıları (görüntü
çözücüleri) bilerek `buf_get_or_zero` kullanır.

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
