# Açık hatalar ve sonraki işler

Bu listede yalnız açık sorunlar tutulur. Çözülen maddeler listeden çıkarılır;
kanıtları, düzeltmeleri ve test kayıtları Git geçmişinden erişilebilir.
Son kullanılan kimlik BUG-086'dır; yeni bulgular BUG-087'den devam eder.
Listeden çıkarılmış numaralar yeniden kullanılmaz.

Bu liste keyfî girdilerde hatasızlık garantisi değildir.

## BUG-065: `copy_tree_contracts` bir kez düştü, nedeni bilinmiyor

- **Ne zaman:** 2026-12-23, `8a00db65`, tam doğrulamanın testleri derlemenin hemen ardından koşarken; 53 sn sürdü (olağanı 20 sn).
- **Bilinen:** çıktısı saklanmadı. Ardından tek başına, yük altında ve disk yoğunken 21 tam koşu geçti; araya girilen bölümler
  144'er kez geçti; küçük boru tamponu da düşürmedi. Süre, testteki 30 sn'lik "kopya başlamadı" beklemesine uyuyor (çıkarım).
- **Durum:** yeniden üretilemedi (2026-12-25'te disk yükü altında 11 koşu daha geçti). `verify.sh` artık düşen testin çıktısını `ctest.log`'a yazıyor; yeniden düşerse oradan bakılır.

## BUG-086: Üç ad değiştirme adımını da bilmeyen dosya sisteminde küçük aralık

- `renameat2`'nin iki biçimi de, `link` de yoksa (ör. bazı FUSE sistemleri) karşılaştırma ile `rename` arasında başka programın yazdığı
  metin kaybolur. Birinden biri varsa kaybolmaz.
- **Kanıt:** `memory_replace_contracts` (`no_new_names`). Gerçek bir dosya sisteminde görülmedi, çağrılar reddedilerek sınandı.

## BUG-084: Direct3D aygıtı giderse resim program kapanana kadar donuk kalıyor

- Sürücü güncellenince ya da kart düşünce program notları kaydetmeyi sürdürür, günlüğe `event=dx_device status=lost` yazar ve bir daha
  çizemez. Toparlanmak için `rend_present`'in bunu söylemesi, çekirdeğin de çizimi kapatıp açması ve dokuları yeniden yüklemesi gerekir.
- **Kanıt:** `dx_window` (`lost`: `Present`'in yanıtı değiştirilerek). Gerçek aygıt kaybı denenmedi.

## BUG-085: Windows'ta ayrı bir oluşturma zamanı kaydı tutulmuyor

- Notun ilk oluşturma zamanı dosyanın kendi zamanına yazılır. O zamanı saklamayan yerde (Wine, bazı ağ diskleri) kayıttan sonra
  oluşturma tarihine göre sıralama değişir.
- **Kanıt:** `win_files_contracts` (`kept_time_is_read_back`, `kept_time_goes_with_the_file`).
