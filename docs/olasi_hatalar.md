# Açık hatalar ve sonraki işler

Bu listede yalnız açık sorunlar tutulur. Çözülen maddeler listeden çıkarılır;
kanıtları, düzeltmeleri ve test kayıtları Git geçmişinden erişilebilir.
Son kullanılan kimlik BUG-060'tır; yeni bulgular BUG-061'den devam eder.
Listeden çıkarılmış numaralar yeniden kullanılmaz.

Bu liste keyfî girdilerde hatasızlık garantisi değildir.

## BUG-060: Bağ aramasının sınırları aramayı kesilmiş saymıyor

- **Kanıt (kod okuması):** `vault_path.dats` klasör başına 64 alt klasör, 12 düzey ve 1.000.000 girdiden sonrasını aramadan
  bırakıyor, sonuç yine `VaultSearchWhole` oluyor.
- **Etki:** 64'ten çok alt klasörü olan bir klasörde var olan not bulunamayabilir; bağa tıklanınca boş sekme açılır, kaydedilirse
  aynı adlı ikinci bir not oluşur.
- **Öneri:** Alt klasör sınırı kalksın ya da büyüsün; kalan sınırlar `VaultSearchCut(IngressTooLarge())` versin.
