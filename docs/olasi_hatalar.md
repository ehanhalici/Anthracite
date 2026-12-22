# Açık hatalar ve sonraki işler

Bu listede yalnız açık sorunlar tutulur. Çözülen maddeler listeden çıkarılır;
kanıtları, düzeltmeleri ve test kayıtları Git geçmişinden erişilebilir.
Son kullanılan kimlik BUG-052'dir; yeni bulgular BUG-053'ten devam eder.
Listeden çıkarılmış numaralar yeniden kullanılmaz.

Bu liste keyfî girdilerde hatasızlık garantisi değildir.

## BUG-051: Düzenlemede katlama konumu iki kez kaydırılıyor

- **Kanıt (kod okuması):** Eklemede `doc_insert_reparse.hats`, silmede `line_heading_pad.hats` hem `folds_apply_edit` hem
  `fold_shift` çağırıyor. İkisi de düzenlemeden sonraki katlamaları kaydırıyor.
- **Etki:** Katlı bir başlığın üstüne yazınca katlama yanlış konuma gidiyor.
- **Öneri:** `fold_shift` kalkar, yalnız `folds_apply_edit` kalır; ekleme ve silme için test yazılır.

## BUG-052: Klasör kopyası sembolik bağda sessizce yarıda kesiliyor

- **Kanıt (kod okuması):** `ingress_need.dats` `copy_named`, `copy_file` hata dönünce kopyayı bırakıyor; sembolik bağ da
  buraya düşüyor. 16 düzey derinlik sınırı ve `make_dir` hatası da aynı yoldan çıkıyor.
- **Etki:** Yarım kopya diskte kalıyor, günlük satırı ve ekranda ileti yok, ağaç yenilenmiyor. Bütçe aşılınca basılan
  `fallback=not_copied` de yanlış: kopyalanan kısım duruyor.
- **Öneri:** Yarım kopya silinmeli ya da `partial_copy_left` denmeli; bağın atlanıp atlanmayacağı davranış kararıdır.
