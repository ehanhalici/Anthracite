# Açık hatalar ve sonraki işler

Bu listede yalnız açık sorunlar tutulur. Çözülen maddeler listeden çıkarılır;
kanıtları, düzeltmeleri ve test kayıtları Git geçmişinden erişilebilir.
Son kullanılan kimlik BUG-067'dir; yeni bulgular BUG-068'den devam eder.
Listeden çıkarılmış numaralar yeniden kullanılmaz.

Bu liste keyfî girdilerde hatasızlık garantisi değildir.

## BUG-065: `copy_tree_contracts` bir kez düştü, nedeni bilinmiyor

- **Ne zaman:** 2026-12-23, `8a00db65`, tam doğrulamanın testleri derlemenin hemen ardından koşarken; 53 sn sürdü (olağanı 20 sn).
- **Bilinen:** çıktısı saklanmadı. Ardından tek başına, yük altında ve disk yoğunken 21 tam koşu geçti; araya girilen bölümler
  144'er kez geçti; küçük boru tamponu da düşürmedi. Süre, testteki 30 sn'lik "kopya başlamadı" beklemesine uyuyor (çıkarım).
- **Durum:** yeniden üretilemedi. `verify.sh` artık düşen testin çıktısını `ctest.log`'a yazıyor; yeniden düşerse oradan bakılır.

## BUG-067: Yerleşim tablosu bozuk bir yazı tipi satırın bütün metnini görünmez yapıyor

- **Belirti:** yazı tipi yükleniyor (`loaded=true`) ama GDEF, GSUB ya da GPOS'u bozuksa o yüzle şekillenen metnin genişliği 0, çizilen
  dörtgeni 0 oluyor. Aynı satırdaki sağlam yüzün metni de gidiyor: yedek yüzün GSUB'u bozukken `abc سلام` satırında `abc` de çizilmiyor.
- **Neden:** `native_shape_cache_parse` tek bozuk tabloda yüzün bütün şekillendirme önbelleğini reddediyor
  (`native_span_shaping reason_code=2`); `font_span_fill` bunu satırı bitiren hata sayıyor (`SpanShaping` → `SpanPartEnds`).
- **Kim etkilenir:** gömülü yüzler sağlam. Dışarıdan gelen yüzler (sistemden bulunan Arapça yedek, sembol ve emoji) etkilenebilir.
- **Test:** `broken_face_golden` bugünkü davranışı kaydediyor (`section mixed_line` ve `width=0` satırları); düzeltme bu satırları değiştirir.
- **Öneri:** bozuk tablo yok sayılsın (tablosu olmayan yüzün yolu, `NativeSubMissing`, zaten var), nedeni bir kez rapor edilsin; metin
  o tablonun özellikleri olmadan çizilsin.
