# Açık hatalar ve sonraki işler

Bu listede yalnız açık sorunlar tutulur. Çözülen maddeler listeden çıkarılır;
kanıtları, düzeltmeleri ve test kayıtları Git geçmişinden erişilebilir.
Son kullanılan kimlik BUG-066'dır; yeni bulgular BUG-067'den devam eder.
Listeden çıkarılmış numaralar yeniden kullanılmaz.

Bu liste keyfî girdilerde hatasızlık garantisi değildir.

## BUG-065: `copy_tree_contracts` bir kez düştü, nedeni bilinmiyor

- **Ne zaman:** 2026-12-23, `8a00db65`, tam doğrulamanın testleri derlemenin hemen ardından koşarken; 53 sn sürdü (olağanı 20 sn).
- **Bilinen:** çıktısı saklanmadı. Ardından tek başına, yük altında ve disk yoğunken 21 tam koşu geçti; araya girilen bölümler
  144'er kez geçti; küçük boru tamponu da düşürmedi. Süre, testteki 30 sn'lik "kopya başlamadı" beklemesine uyuyor (çıkarım).
- **Durum:** yeniden üretilemedi. `verify.sh` artık düşen testin çıktısını `ctest.log`'a yazıyor; yeniden düşerse oradan bakılır.
