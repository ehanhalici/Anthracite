# Açık hatalar ve sonraki işler

Bu listede yalnız açık sorunlar tutulur. Çözülen maddeler listeden çıkarılır;
kanıtları, düzeltmeleri ve test kayıtları Git geçmişinden erişilebilir.
Son kullanılan kimlik BUG-085'tir; yeni bulgular BUG-086'dan devam eder.
Listeden çıkarılmış numaralar yeniden kullanılmaz.

Bu liste keyfî girdilerde hatasızlık garantisi değildir.

## BUG-065: `copy_tree_contracts` bir kez düştü, nedeni bilinmiyor

- **Ne zaman:** 2026-12-23, `8a00db65`, tam doğrulamanın testleri derlemenin hemen ardından koşarken; 53 sn sürdü (olağanı 20 sn).
- **Bilinen:** çıktısı saklanmadı. Ardından tek başına, yük altında ve disk yoğunken 21 tam koşu geçti; araya girilen bölümler
  144'er kez geçti; küçük boru tamponu da düşürmedi. Süre, testteki 30 sn'lik "kopya başlamadı" beklemesine uyuyor (çıkarım).
- **Durum:** yeniden üretilemedi. `verify.sh` artık düşen testin çıktısını `ctest.log`'a yazıyor; yeniden düşerse oradan bakılır.

## BUG-071: Yarıda kalan kayıttan sonraki kayıt, `.anthracite.tmp`'deki metni siliyor

- **Ne zaman:** başka program notu bizim okumamız ile yer değiştirme arasında yazar, program da yer değiştirmeden hemen sonra ölür ya
  da geri yer değiştirme düşer. Onların metni `.anthracite.tmp`'de kalır; o klasördeki bir sonraki kayıt aynı ada yazar.
- **Kanıt:** `memory_replace_contracts` (`next_save`, 30 sıra); gerçek dosya sisteminde SIGKILL ile.
- **Karar bekliyor:** kalan dosya kullanıcıya nasıl gösterilecek.

## BUG-072: Geri yer değiştirme düşünce yanıt yanlış

- `put_back` düşerse notta bizim metnimiz vardır, yanıt ise "başkası yazdı" der; onlarınki `.anthracite.tmp`'dedir ve günlüğe yazılır.
- **Kanıt:** `memory_replace_contracts` (`no_way_back`, 10 sıra).

## BUG-073: Yer değiştirme bilmeyen dosya sisteminde küçük aralık

- `renameat2` yoksa karşılaştırma (yeni notta: adın boş olduğu sorusu) ile adlandırma arasında yazılan kaybolur.
- **Kanıt:** `memory_replace_contracts` (`no_swap`, `no_free_name`, ikişer sıra).

## BUG-074: Adı 251 bayttan uzun not kaydedilemiyor

- Geçici ad `<ad>.tmp` dosya sisteminin 255 baytlık sınırını aşıyor (`src/os_posix/files_plan.dats`). Kayıt hata verir, not bozulmaz.
- **Kanıt:** `system_files_contracts` (`file_of_the_longest_name_is_saved`).

## BUG-075: Açık klasörde olmayan ad "açılamadı" diye söyleniyor

- `open_dir_in`, yüzün dediği `DirIsAbsent` yerine `DirNotOpened` döner (`src/os_posix/files_dir.dats`).
- **Kanıt:** `system_files_contracts` (`open_directory_tells_of_no_entry`).

## BUG-076: Ağaçtan çıkan ya da nokta adı alan klasör izlenmeye devam ediyor

- Değişiklikleri eski yoluyla söylenir (`src/os_linux/watch_linux.dats`).
- **Kanıt:** `system_watch_contracts` (`directory_moved_out_is_watched_no_more`, `directory_turned_dot_is_left_out`).

## BUG-077: Açılıp hemen silinen ya da adı değişen klasör izleyiciyi kalıcı "eksik" yapıyor

- İki yoklama arasında `mkdir d; rmdir d` ya da `mkdir d; mv d e` yeter; ardından her değişiklikte bütün ağaç yeniden taranır.
- **Kanıt:** `system_watch_contracts` (`passing_directory_leaves_the_watcher_whole`, `directory_named_twice_leaves_the_watcher_whole`).

## BUG-078: Kullanıcının `.tmp` ile biten dosyası hiç söylenmiyor

- Programın kendi geçici dosyası sanılıyor, izleyici ise "tamım" diyor (`is_temporary`).
- **Kanıt:** `system_watch_contracts` (`file_named_tmp_is_told`).

## BUG-079: İzlenen kökün ya da üst klasörünün adı değişince izleyici "tamım" diyor

- Yolun artık başka bir klasörü (ya da hiçbir şeyi) gösterdiği anlaşılmaz (`IN_MOVE_SELF` dinlenmiyor).
- **Kanıt:** `system_watch_contracts` (`renamed_tree_is_not_complete`, `tree_whose_directory_is_renamed_is_not_complete`).

## BUG-080: İzleyici 20000 klasör açılışından sonra kalıcı eksik

- Silinen klasörün tablodaki gözü geri kullanılmıyor (`WATCH_LIMIT`). Ölçüldü, sözleşmede cümlesi yok.

## BUG-081: Wayland'da büyütülen pencere geri küçültülünce büyük kalabilir

- Bileşimci boyutu programa bırakırsa (0x0) pencere o anki boyunu seçiyor; büyütülmeden önceki boyunu saklamıyor. Mutter ve KWin
  boyutu kendileri söyler; Weston söylemez. Koddan okundu, denenmedi.

## BUG-082: Wayland'da ilk karenin belleği verilmezse pencere ilk olaya kadar açılmıyor

- Bileşimcide geri verilecek tampon olmadığından `frame_later` yeniden çizim istemez; sonraki herhangi bir olay çizdirir. Bellek ya da
  dosya tanıtıcısı tükenmişken görülür (sahte bileşimcide 3 sn beklendi, `KindExpose` gelmedi).

## BUG-083: Windows'ta yarıda kalan kayıttan kalan metin açılışta söylenmiyor

- Yer değiştirme yarıda kesilirse notun eski metni klasörde `.anthracite-old-<özet>.tmp` adıyla kalır (`src/os_win/files_swap.dats`).
  Metin kaybolmaz ve o an günlüğe yazılır, ama sonraki açılışta kullanıcıya söylenmez. BUG-071'in Windows'taki karşılığıdır.

## BUG-084: Direct3D aygıtı giderse resim program kapanana kadar donuk kalıyor

- Sürücü güncellenince ya da kart düşünce program notları kaydetmeyi sürdürür, günlüğe `event=dx_device status=lost` yazar ve bir daha
  çizemez. Toparlanmak için `rend_present`'in bunu söylemesi, çekirdeğin de çizimi kapatıp açması ve dokuları yeniden yüklemesi gerekir.
- **Kanıt:** `dx_window` (`lost`: `Present`'in yanıtı değiştirilerek). Gerçek aygıt kaybı denenmedi.

## BUG-085: Windows'ta ayrı bir oluşturma zamanı kaydı tutulmuyor

- Notun ilk oluşturma zamanı dosyanın kendi zamanına yazılır. O zamanı saklamayan yerde (Wine, bazı ağ diskleri) kayıttan sonra
  oluşturma tarihine göre sıralama değişir.
- **Kanıt:** `win_files_contracts` (`kept_time_is_read_back`, `kept_time_goes_with_the_file`).
