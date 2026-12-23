# Açık hatalar ve sonraki işler

Bu listede yalnız açık sorunlar tutulur. Çözülen maddeler listeden çıkarılır;
kanıtları, düzeltmeleri ve test kayıtları Git geçmişinden erişilebilir.
Son kullanılan kimlik BUG-064'tür; yeni bulgular BUG-065'ten devam eder.
Listeden çıkarılmış numaralar yeniden kullanılmaz.

Bu liste keyfî girdilerde hatasızlık garantisi değildir.

## BUG-063: katlanmış satırda başlayan düğümün yüksekliği düzenlemeden sonra 0 kalıyor

- **Ne zaman:** düğüm katlanmış bir satırda başlayıp görünür bir satırda bitiyor ve düzenleme onun altındaysa.
- **Neden:** `sync_one_node_hidden` (`find_line_owner_node.hats`) düğümün boyunu siliyor; `restamp` düzenlemeden önce biten düğümleri
  atladığı için boy geri gelmiyor. Baştan kurulan yerleşim doğru boyu veriyor.
- **Yeniden üretme:** `edit_wrap_contracts <not> 3 40` (tohum 4 de düşer); not, "sahip / tablo / iç içe liste / düz satır"
  bloğunun üç kez yinelenmesidir. Çıktı: `part=node_geometry first=57 entry=115`.
- **Durum:** `28fc6e7e`'de de var; düzeltilmedi.

## BUG-064: ağaçtan not ya da klasör silinince kalan sekmelerin bölmesi ve geçmişi kayıyor

- **Ne zaman:** silinenin sekmesi açıkken ve onun sağında başka sekmeler varken; en çok bölünmüş görünümde görülür.
- **Neden:** `exec_tree_delete` (`context_menu_actions.hats`) sekmeleri `tabs_discard_matching` ile topluca atıyor; bölme tablosundan
  ve ileri/geri geçmişinden o sekmelerin kaydı çıkarılmıyor, tablo yalnız sondan kısalıyor. Tek sekme kapatmada kayıt
  `tab_closed` ile düşüyor.
- **Durum:** koddan okundu, yeniden üretilmedi; `28fc6e7e`'de de var, düzeltilmedi.
