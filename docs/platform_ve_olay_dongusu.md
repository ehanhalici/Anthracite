# Pencere ve olay döngüsü

[win.sats](../src/win/win.sats) pencerenin ortak yüzüdür: `Plat` sahibini, açmayı, boyutu, panoyu ve
kapatmayı bildirir, hiçbir kütüphanenin adını anmaz. Girdinin tipleri (tuş, işaretçi, düzenleyici
tuşlar) [input.sats](../src/win/input.sats) içindedir. Arka uç derlemede seçilir
(`ANTHRACITE_WINDOW`, [Backend.cmake](../cmake/Backend.cmake)):

| Dizin | İş |
|---|---|
| [win_x11](../src/win_x11) | X11 bağlantısı, pencere, olaylar, giriş yöntemi, pano |
| [win_wl](../src/win_wl) | Wayland: protokol, pencere, ölçek, olaylar, klavye, pano; libwayland ve libxkbcommon yok |
| [win_android](../src/win_android) | Android: Java kabuğunun iletileri, pencerenin gelişi ve gidişi, Java'nın çağırdığı iki giriş |
| [surf_gl_android](../src/surf_gl_android) | EGL: OpenGL ES bağlamı, pencere varken ona, yokken kimsenin görmediği yüzeye çizer |
| [surf_gl_x11](../src/surf_gl_x11) | GLX: görselin seçimi, bağlam, karenin pencereye verilmesi ([present.sats](../src/gfx/present.sats)) |
| [surf_cpu_x11](../src/surf_cpu_x11) | İşlemciyle çizilen karenin değişen satırları X11 penceresine |
| [surf_gl_wl](../src/surf_gl_wl) | EGL ve GBM: OpenGL karesi ekran kartının tamponuyla Wayland penceresine |
| [surf_cpu_wl](../src/surf_cpu_wl) | İşlemciyle çizilen karenin değişen satırları paylaşılan bellekle Wayland penceresine |

`Plat`'ın tanımı arka ucun `win_state.sats` dosyasındadır. Program onu yalnız ortak yüzden görür;
M009 arka uç dosyalarının dışarıdan içe alınmasını reddeder.

## Yaşam döngüsü

`plat_open` ya `PlatReady` ya da nedeniyle `PlatRefused` döner; `rend_open` da öyledir
(`RendReady`, `RendRefused`). Kare `rend_present` ile verilir. Ham olay okuması ve bekleme
(`plat_next`, `plat_reply`, `plat_read`, `plat_pending`, `plat_wait`) ham yüzdedir
([win_events.sats](../src/win/win_events.sats)); kabuk `ingress_pending` ve `ingress_wait` ile bekler,
olayları yalnız `ingress_next_event` okur ve tipli `Event`'e çevirir.
Çizici pencere açıldıktan sonra hazırlanır. Kapanışta çizici ve pencere
sırayla bırakılır. Ekran açılamaması yapılandırılmış hata üretir ve
platform kaynağı bırakıldıktan sonra `exit(1)` ile sonuçlanır (BUG-001 çözüldü).

[event_loop](../src/core_runtime/event_loop.dats) olayları bekler/yönlendirir;
[application](../src/core_runtime/application.dats) çalışma alanını yürütür.
[event_repaint](../src/core_runtime/event_repaint.dats) olayın yeniden çizim
isteyip istemediğini ayırır. `app_work_pending` gömü ön-hazırlığı veya görünür
arama işi beklediğinde
yeni olay gerekmeden kare üretir ve bloke beklemez. Her karede görünür gerçek
içerik hazırlanır; yakın gömü miss'leri 4 ms esnek iş bütçesine tabidir. İşler
bitince `app_idle_wait` kalan gezinme vurgusu süresini yukarı yuvarlanmış
milisaniye olarak verir. Bir saniyelik vurgu süresi dolunca olay gelmese de bir
kare çizilir ve vurgu temizlenir; zamanlayıcı yoksa `ingress_wait(~1)` ile bloke
beklemeye döner. Arama ham metni dosyalar arasında 4 ms esnek bütçeyle işler;
tek dosyanın okunması/dönüştürülmesi ve katalog taraması atomiktir, kesin kare
süresi garantisi değildir. Olay olmayan ve işi bitmiş durumda
her ortamda tam yüzde sıfır CPU sayısal garantisi verilmez.

## Android

Program orada `main` ile başlamaz: `libanthracite.so` olur, [android/java](../android/java) altındaki kabuk onu yükler ve 8 MiB
yığınlı kendi iş parçacığında `Native.run` ile çalıştırır. Klasörlerin yeri ortamdan gelir (`Program.java`); kasayı, masaüstündeki
gibi, ayarlar söyler. Süreçte tek program vardır, bitince süreç de biter.

İki yan aynı süreçte üç soketle konuşur ([android_link.sats](../src/win_android/android_link.sats),
[java_side.sats](../src/os_android/java_side.sats)):

- **İletiler** dört sayıdır; [android_message.sats](../src/win_android/android_message.sats) her dört sayıyı tipli bir değere
  çevirir, anlamsızı `ToldNonsense` olur. Saf olduğu için `android_message_contracts` her sistemde koşar.
- **Pencere** (`ANativeWindow`) ikinci soketten, onu yazan tek yerden (`Native.give`) tipli bir hak olarak gelir (`WindowHeld`).
- **Metinler** üçüncü soketten akar. Java'nın metni olan iletisi uzunluğunu söyler, program onu olayı kuyruktan alırken okur.
  Atılan olayın metni de okunup atılır, yoksa sonraki ileti onu alırdı. Program da buradan Java'dan iş ister (`JavaAsk`: bağlantı
  aç, klasör sor, metni göster, klavyeyi aç, panoya koy, panoyu ver).

Sistemin haberleri (`SystemNews`, [system_news.sats](../src/win/system_news.sats)) pencere olaylarıyla aynı sırada gelir:

- `NewsRest`: program arka plana geçiyor. Android süreci ondan sonra haber vermeden öldürebilir; notlar ve oturum o anda yazılır.
- `NewsFolder`: sorulan klasör artık açık, kasa odur.
- `NewsFront`: program yeniden önde. Bir şey taranmaz: arka plandaki değişiklikleri de izleyici (inotify) bildirir.

**Klavye** Java'nındır ve belgeyi değil, programın gösterdiği bir kopyayı düzenler ([text_field.sats](../src/win/text_field.sats),
[Typing.java](../android/java/org/anthracite/Typing.java)):

- Program her kareden önce odaktaki metnin imleç çevresini gösterir (`app_field_show`, seçimin iki yanından 2 KB). Pencere yalnız
  değiştiyse gider. Seçim bundan büyükse pencere boştur, yazılan seçimin yerine geçer.
- Her gösterimin numarası vardır. Klavyenin yaptığı, kopyada tek bir değişiklik olarak (`NewsEdit`: aralık, yeni metin, seçim) o
  numarayla döner. Önce programın kendi kopyasına uygulanır (`field_edited`): eski gösterimin değişikliği atılır (`EditStale`),
  karakterin ortasına düşen ya da kopyanın dışına çıkan anlamsızdır (`EditNonsense`). Belge ancak ondan sonra değişir.
- Yalnız satır sonu gelen değişiklik Enter tuşudur: liste ve alıntı masaüstündeki gibi sürer.
- Donanım klavyesi ve klavyenin tuş olarak yolladıkları (`TOLD_KEY`) masaüstünün tuş yolundan geçer, kısayollar da öyle çalışır.
- Oluşmakta olan sözcüğün altı çizilmez. Masaüstünde `plat_shows_field` yanlıştır, bu yolun hiçbiri koşmaz.

**Ölçek** ekranın yoğunluğudur ([screen_fit.sats](../src/foundation/screen_fit.sats), `ScreenFit`). Yerleşim, olaylar ve bütün `UI_*`
ölçüleri programın kendi pikselinde kalır; Android'de o piksel 1 dp'dir. Yoğunluk (64'te bir, masaüstünde 64) yalnız iki yere girer:

- OpenGL aygıtına (`gpu_fit`): görüntü alanı ekranın kendi pikseli, izdüşüm ve kırpma programınki.
- Yazı tipi mürekkebine (`font_set_density`): glifler ekranın pikselinde çizilir, ilerlemeler programın pikselinde kalır. Bu yüzden
  satır sonları yoğunlukla değişmez.

Yoğunluk 64'te bütün hesaplar eskisinin aynısıdır; masaüstünün görüntüleri bu yüzden değişmez. Eğik simge çizgileri `rend_slant` ile
masaüstünde aynı noktalardan, ince ekranda düz tek çizgiden oluşur.

**Dokunma** iki basamaktır. Java parmağın yerini ve zamanını olduğu gibi yollar (`TOLD_TOUCH_*`), kaymanın ve uzun basmanın sınırlarını
da sistemden okuyup verir. Ne anlama geldiğine saf tanıyıcı karar verir ([touch.sats](../src/win/touch.sats), `touch_contracts`):

- Kısa dokunuş sol tuşun basılıp bırakılmasıdır, ardından işaretçi pencereden çıkar ki altında bir şey işaretli kalmasın.
- Öbürleri `NewsTouch` olur: uzun basma, çekme (başı, yeri, sonu), iki parmağın açılması ve kapanması.
- Hızla bırakılan sayfa süzülür: tanıyıcı, parmak sürüyormuş gibi `GesturePulled` vermeyi sürdürür. Hız 64'te bir pikselle tutulur, bu
  yüzden gidilen yol kare hızına bağlı değildir. Dokunan parmak süzülmeyi durdurur.
- Zaman tanıyıcının içinde değildir: `plat_wait` ancak bir şey beklenirken (`touch_due`) kısa bekler, boşta yine süresiz uyur.

Klavye açılınca Android görünümü küçültür; yeni boyut imleci izlemeyi ister (`field_resized`), imleç satırı görünür kalır.

Android program ekrandan çıkınca pencereyi geri alır. Java o sırada `surfaceDestroyed` içinde bekler; program pencereyi bırakıp
`link_let_go` ile yanıt verir. Bağlam ve dokular 1×1'lik yüzeyde yaşar, pencere dönünce ilk kare hemen çizilir. Bağlam da
yitmişse yenisi kurulur, çizici `PresentedAnew` ile dokularını yeniden yükler. Görünmeyen kare ekranı beklemediği için 16 ms uyur.

Elle denendi (2026-12-31): ASUS_X018D (Android 8.1, Mali-T860) ve emülatör (Android 17, 16 KB sayfa) üzerinde not açma, kaydırma,
çıkıp dönme, ekranı kapatıp açma ve yan çevirme. Telefonda 58 MB bellek; önde boştayken işlemci kullanımı sıfır.

Dosyalar için aynı gün denendi. Telefonda (sdcardfs) ortak depolamadaki kasada başka kullanıcının yazdığı not hem öndeyken hem
arka plandayken geldi. Düzenlemenin ardından öldürülen süreç açılınca metni geri getirdi ve kaydetti. İzin geri alınınca kasa
açılmadı, nedeni bildirim satırında yazdı. Emülatörde (Android 17, ortak depolama FUSE) klasör seçimi izinle birlikte kasayı açtı;
işaretlenen görev, programdan çıkılıp süreç öldürüldükten sonra dosyada ve yeniden açılan programda duruyordu.

Klavye emülatörde Gboard ile denendi: İngilizce ve Arapça yazma, öneri seçme, otomatik düzeltme ve klavyenin onu geri alması, adım adım
geri alma, Android panosuna kopyalama ve oradan yapıştırma. Telefonda (Android 8.1) üreticinin klavyesiyle Türkçe yazma ("yagmur"dan
"yağmur"a düzeltme), sözcüğün ortasına yazma, silme ve arama alanı denendi.

Dokunma emülatörde ve telefonda (Android 8.1) denendi: kaydırma, süzülme, sözcük seçme, tutamakla seçimi uzatma, iki parmakla yazı
boyutu, alt menü. Parmağın üzerine gelmesi alt menüyü açmaz, yalnız basması açar: alt menü dar ekranda parmağın altına gelir, tek
dokunuş ondan da seçerdi (`selftest_touch_menu`).

Android'in geri hareketi Java'dan `Link.BACK` iletisiyle gelir ve `NewsBack` olur; ne kapatacağını arayüz seçer (`on_back`). Kapatacak
bir şey kalmadıysa program `plat_go_behind` ile kendini öbür uygulamaların arkasına aldırır, süreç yaşar.

Telefon düzeni telefonda (360 dp) ve emülatörde (411 dp) denendi: yan panel, arama, kartlar, ayarların listesi ve bölümü, alttan
açılan menüler. Ekranın altında seçilen sözcük sayfa açılınca görünen alanın ortasına geldi, kapanınca eski yerine döndü. Kaydırılmış
not, süreç öldürülüp açılınca aynı satırda ve aynı pikselde durdu.

## Pano ve testler

[clipboard](../src/core_runtime/clipboard.dats) X11 seçim iletişimini;
[selftest](../src/core_runtime/selftest.dats) mevcut grafik test orkestrasyonunu taşır.
`event_repaint_contracts` on bir olay varyantını ve dört repaint birleştirmesini
sınar. Grafik selftest ayrıca pano, bekleme ve alt sistem sonuçlarını kontrol eder.

`runtime_selftest` font/belge/görsel/uygulama sonuçlarını pano, bekleme ve izlenen
canlı tampon bütçesi bayraklarıyla birleştirir; yalnız hepsi `1` ise başarı döner.
Başarısızlıkta `event=selftest status=failed` yazılır. Renderer'ı `runtime_selftest`
kapatır ve bütçeyi ondan sonra ölçer; `main` platformu kapatır, sonra başarısız selftest için `exit(1)` çağırır.

Wayland için kurulmuş programın testleri bir Weston içinde koşar:
`python3 tests/win_wl/in_weston.py [--on <X11 ekranı ya da card>] <weston> ctest …`; `card` ekransızdır ve kartla
çizer, OpenGL programı onu ister. Bir programı dışarıdan, dosyalarına bakarak baştan sona
[end_to_end.py](../tools/verify/end_to_end.py) dener; tek statik dosya olan programı (`musl`) kütüphanesi, yazı tipi ve
yardımcı programı olmayan boş bir kökte çalıştırır.

X11 programının testi için geçerli X11/GLX ekranı gerekir. Grafik CTest sarmalayıcısı ekran
yokluğunu başarılı test saymaz; sonuç bayraklarını kontrol eder ve zaman aşımı uygular.
`selftest_no_display` ekran gerektirmeden hem normal başlatmanın hem `--selftest`
çağrısının tam olarak `1` döndürdüğünü denetler; sinyal veya zaman aşımı başarı
sayılmaz. `graphics_selftest_failure` boş çalışma dizininde göreli font yüklemesini
başarısız kılar; gerçek alt selftest ve toplam sonuç için `0` bayrağı/`exit(1)`
yolunu sınar. Bu testler üretim koduna hata enjeksiyonu anahtarı eklemez.
Selftest fixture'ları süreç başına özel geçici kök kullanır (BUG-007 çözüldü).
