# Açık hatalar ve sonraki işler

Bu listede yalnız açık sorunlar tutulur. Çözülen maddeler listeden çıkarılır;
kanıtları, düzeltmeleri ve test kayıtları Git geçmişinden erişilebilir.
Son kullanılan kimlik BUG-055'tir; yeni bulgular BUG-056'dan devam eder.
Listeden çıkarılmış numaralar yeniden kullanılmaz.

Bu liste keyfî girdilerde hatasızlık garantisi değildir.

## BUG-053: Klasör listelerken okuma hatası dizin sonu sayılıyor

- **Kanıt (kod okuması):** `os/fs.cats` `anth_dirnext`, `readdir` NULL dönünce 0 veriyor; `errno`'ya bakmadığı için okuma
  hatası ile dizinin sonu ayrılmıyor.
- **Etki:** Disk ya da ağ hatasında klasör kopyası eksik kalıp "tamam" diyebilir; ağaç ve arama kataloğu eksik görünebilir.
- **Öneri:** `DirNext` sonucuna `IngressError` taşıyan bir hata durumu eklenir; kopya bu durumda geri alınır.

## BUG-054: Katlı başlığın satır başı değişince katlama düşüyor

- **Kanıt (kod okuması):** Başlık düzeyi değiştirme (`tabs_set_line_prefix`) öneki satır başından silip yeniden yazıyor;
  `folds_apply_edit` satır başındaki katlamayı silinen aralıkta sayıyor. `doc_wrap` ve biçim temizleme de seçim satır
  başını içeriyorsa aynı yoldan geçiyor. Satırın tam başına satır sonu olmadan yazınca (`## H` yerine `### H`) katlama
  satırın içine kayıyor.
- **Etki:** Katlı başlık açılıyor.
- **Öneri:** Katlama düzenlemeden sonra kendi satırının başına bağlansın.

## BUG-055: Silinen katlı bölüm geri alınınca açık geliyor

- **Kanıt (kod okuması):** Geri alma anlık görüntüsü katlama tutmuyor; silmede düşen katlama geri gelmiyor.
- **Etki:** Metin geri gelir, bölüm açık görünür.
- **Öneri:** Anlık görüntü katlama tablosunu da taşısın (bellek etkisi ölçülmeli).
