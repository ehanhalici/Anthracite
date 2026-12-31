# İşletim sistemi, dosyalar, yapılandırma ve tanılama

`src/os` işletim sisteminin ortak yüzüdür: hiçbir sistem çağrısının adını anmaz, her cevap tiplidir.

| Yüz | İş |
|---|---|
| [files.sats](../src/os/files.sats) | dosya ve dizin işlemleri, dosya zamanları, kaydedilmemiş kopyanın yolu |
| [process.sats](../src/os/process.sats) | argümanlar, ortam, saat, bekleme, bellek ölçümü |
| [change_watch.sats](../src/os/change_watch.sats) | bir klasör ağacındaki değişiklikler (veri: [changes.sats](../src/os/changes.sats)) |
| [instance_lock.sats](../src/os/instance_lock.sats) | tek kopya kilidi |
| [desktop.sats](../src/os/desktop.sats) | bağlantı açma, kurulu yazı tipini bulma |
| [wake.sats](../src/os/wake.sats), [stop_signal.sats](../src/os/stop_signal.sats) | olay beklemesini uyandıran kaynak, kapatma isteği |
| [machine.sats](../src/os/machine.sats) | işlemci çekirdekleri: boş olanlar, önbellek payı, yük (yalnız işçi havuzu için) |
| [diag.sats](../src/os/diag.sats) | günlük satırı |

Gerçekleme dört dizindedir: [os_posix](../src/os_posix) yalnız POSIX'te bulunan çağrıları,
[os_linux](../src/os_linux) yalnız Linux'ta bulunanları (inotify, `renameat2`, `statx`, `/proc`) kullanır. Masaüstü ile Android'in ayrıldığı yerler
[os_desktop](../src/os_desktop) ve [os_android](../src/os_android)'dedir: bağlantı ve klasör açma, kopyaların klasörü, numarayla
yapılan çağrıların serbest olup olmadığı. Windows'unki [os_win](../src/os_win)'dedir.
Ham bağlar `*_c.sats` dosyalarındadır ve onları yalnız kendi dizinleri içe alır. Bir sistem çağrısının
`int` cevabı bir kez, [answers.sats](../src/os/answers.sats) kapılarından geçerek tipe çevrilir.
Pencereler olayları [wait.sats](../src/os_posix/wait.sats) ile bekler: pencere bağlantısı, dosya izleyicisi ve kapatma isteği aynı
beklemeyi bitirir. `base/` altındaki birimler programın geri kalanına dayanmaz ve her çalıştırılabilir dosyaya bağlanır.

`fs_write_buf(path, buffer, bytes)` yol alır ve dosyayı tek adımda değiştirir;
ilk parametresi dosya tanıtıcısı değildir. `swap_paths(a, b)` iki dosyanın yerini değiştirir: sonrasında
`b`, `a`'nın o andaki içeriğini tutar, yani başka bir programın yazdığı kaybolmaz.

Android'de bu adım yoktur. 11'den önceki sürümler `renameat2` ve `statx` çağıran süreci öldürür, bu yüzden orada hiç çağrılmazlar
(`has_numbered_calls`, [files_place.sats](../src/os_linux/files_place.sats)); sonrakilerde ortak depolama yer değiştirmeyi ve sabit
bağı tanımaz. Not o zaman yanına taşınır, yeni metin boş kalan ada yalnız orada bir şey yoksa yazılır
([ingress_need.dats](../src/ingress/ingress_need.dats), "Without a change of places").

Kaydedilmemiş kopyanın yolu `vfs_path_of` / `vfs_name_of` ile üretilir: masaüstünde bellekteki `/dev/shm/anthracite`, Android'de
programın kendi klasöründeki `unsaved`. Belge tarafındaki
`doc_save_vfs` ve `doc_save_physical` yollarıyla birlikte değerlendirilir.
Geçici dosya, yazma/senkronizasyon ve yeniden adlandırma işlemlerinin hata
durumları kaynakta denetlenmelidir; yalnız `rename` kullanılması her donanım ve
güç kaybı senaryosu için veri kaybını matematiksel olarak sıfırlamaz.

## Ayarlar ve oturum

[conf.sats](../src/config/conf.sats) / [conf.dats](../src/config/conf.dats)
vault seçimi, oturum, açık sekme/panel durumu ve `keybindings.json` klavye
kısayollarını saklar. JSON ve oturum yardımcıları özel uygulama gruplarına
ayrılmıştır. `ANTHRACITE_CONFIG_DIR` test ve ayrı kurulumlar için mevcut
yapılandırma yolu geçersiz kılma anahtarıdır.

`session.json` her sekmenin yerini ilk görünen satır (`line`) ve o satırın içindeki kayma (`scroll`, piksel) olarak tutar. Yalnız piksel
yetmez: satırların yüksekliği ölçülmeden bilinmez, yeniden açılışta üstteki satırlar daha ölçülmemiştir ve aynı piksel ileri bir satıra
düşer. İlk kare o satırın çevresini ölçüp oradan başlar (`doc_request_place`). `line` alanı olmayan eski dosyada kayma notun başından
sayılır. `selftest_session_place` sarılan uzun satırlı bir notla bunu denetler.

## Tanılama ve doğrulama

[diag.sats](../src/os/diag.sats) günlük seviyelerini, `os_posix/base` günlük satırını ve
tanılama tamponunu taşır. Fonksiyon imzaları doğrudan bu sözleşmeden okunur;
eski belgelerdeki iki parametreli örnekler bütün log API'sini temsil etmez.

`workspace_config_contracts`, `workspace_keymap_contracts` ve `workspace_history_contracts`
benzersiz yapılandırma dizininde aktif vault, oturum, Emacs tarzı `keybindings.json`
ve sekme gezinme geçmişini round-trip ile doğrular.
Grafik selftest ayrıca belge/VFS ve dosya taşıma kontrollerini içerir.
Yeni testler benzersiz geçici kök kullanmalıdır; eski sabit fixture yolları
BUG-007 kapsamında giderilmiştir: grafik selftest `mkdtemp` ile özel bir
`/tmp/anthracite-selftest-*` kökü açar; alt testler yolları bu kökten üretir.
Fixture'lar inceleme için korunur. Sistem tahsisleri `mem_live` kapsamı dışındadır.
