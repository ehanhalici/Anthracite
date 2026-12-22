# Açık hatalar ve sonraki işler

Bu listede yalnız açık sorunlar tutulur. Çözülen maddeler listeden çıkarılır;
kanıtları, düzeltmeleri ve test kayıtları Git geçmişinden erişilebilir.
Son kullanılan kimlik BUG-058'dir; yeni bulgular BUG-059'dan devam eder.
Listeden çıkarılmış numaralar yeniden kullanılmaz.

Bu liste keyfî girdilerde hatasızlık garantisi değildir.

## BUG-056: Eksik okunan katalogda "arama eksik" göstergesi yanmıyor

- **Kanıt (kod okuması):** `DirListed` listelemenin kesildiğini taşımıyor; kesilme yalnız günlüğe yazılıyor
  (`fallback=dir_listing_cut`). Aynı nedenle dosya ağacında eksik satırın seçimi ve açık/kapalı durumu düşebilir.
- **Etki:** Disk hatası sırasında o klasörün notları sonuçlarda çıkmıyor, kullanıcı aramanın eksik olduğunu görmüyor.
- **Öneri:** `DirRead` kesilme nedenini taşısın, katalog bunu `IxCoverCut` ile göstersin.

## BUG-057: Kesilen bağ araması boş bir not açıyor

- **Kanıt (kod okuması):** `vault_resolve` not bulunamayınca `vault/rel` yolunu veriyor; arama `VaultSearchCut` ile
  kesildiğinde de aynı yol kullanılıyor.
- **Etki:** Disk hatası sırasında bağa tıklanınca boş sekme açılıyor; kaydedilirse kasa kökünde aynı adlı ikinci bir not
  oluşur. Asıl dosyaya dokunulmaz.
- **Öneri:** Kesilen aramada bulunamayan not açılmasın, neden kullanıcıya gösterilsin.

## BUG-058: Açılamayan klasör sessizce atlanıyor

- **Kanıt (kod okuması):** `dir_open` hatası listelemede `DirMissing`, izleyicide `None_vt` oluyor; klasör yok ile izin ya da
  disk hatası ayrılmıyor, günlük satırı yok.
- **Etki:** Klasör ağaçta ve aramada boş görünüyor, izleyici eksik olduğunu bildirmiyor.
- **Öneri:** Açma sonucu `IngressError` taşısın, BUG-053'teki yoldan geçsin.
