# Açık hatalar ve sonraki işler

Bu listede yalnız açık sorunlar tutulur. Çözülen maddeler listeden çıkarılır;
kanıtları, düzeltmeleri ve test kayıtları Git geçmişinden erişilebilir.
Son kullanılan kimlik BUG-061'dir; yeni bulgular BUG-062'den devam eder.
Listeden çıkarılmış numaralar yeniden kullanılmaz.

Bu liste keyfî girdilerde hatasızlık garantisi değildir.

## BUG-061: Kasa değişince yeni kasanın açık klasörleri kayboluyor

- **Kanıt (kod okuması):** `vault_switch_finish` (`init_vault_tabs.hats`) `s.tn`'i sıfırlamıyor. Yeni kasanın `open_dirs`'ü
  oturumdan yüklendikten sonra ilk `sync_open_dirs_from_tree` (ağaç yenilenirken ya da oturum kaydedilirken) onu eski
  kasanın satırlarıyla eziyor.
- **Etki:** Yeni kasada açık bırakılan klasörler kapalı gelir; oturum kaydedilince kayıt da eski kasanın klasörleriyle
  değişir. Yeni kasanın listesi kesikse eski kasanın yolları tam liste gelene kadar oturumda kalır.
- **Öneri:** Kasa değişirken eski ağaç satırları (`tree`, `tmeta`, `topen`, `tn`) ve seçim temizlensin; test, iki kasa arasında
  gidip gelerek açık klasörlerin durduğunu sınasın.
