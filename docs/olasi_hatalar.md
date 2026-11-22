# Açık hatalar ve sonraki işler

Bu listede yalnız açık sorunlar tutulur. Çözülen maddeler listeden çıkarılır;
kanıtları, düzeltmeleri ve test kayıtları Git geçmişinden erişilebilir.
Son kullanılan kimlik BUG-043'tür; yeni bulgular BUG-044'ten devam eder.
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
  `event=selftest status=failed` görüldü. Aynı test hemen ardından tek başına üç kez
  koşulduğunda üçünde de geçti. Değişiklik, X11 pano kodu ve bellek dengesi
  (`delta_bytes=0`) ile ilgili değil.
- **Olası neden (doğrulanmadı):** Selftest, X seçim sahipliğini alıp kendi panosunu
  geri okuyor. Masaüstündeki bir pano yöneticisi sahipliği o arada kaparsa okuma
  boş dönüyor. `clipboard_selftest` beklemesi, sahipliği kaybetme durumunu ayırt etmiyor.
- **Sonraki adım:** `SelectionClear` olayında açık bir "sahiplik kaybedildi"
  sonucu döndürüp testte yeniden denemek ve ayrıca raporlamak.
