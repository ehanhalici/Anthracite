# Çalışma alanı, etkileşim ve görsel yerleşim

UI doğrudan OpenGL çizimi yapan yerel bileşenler kullanır. Genel yerleşim
üst bar, yan panel, sekmeler ve bir/iki belge bölmesinden oluşur. RAD Debugger
esintisi tasarım bağlamıdır; bağımlılık veya birebir API uyumluluğu değildir.

## Gruplar

| Grup | Görev |
|---|---|
| [application](../src/ui_workspace/application) | App sahibi, başlangıç, olay yönlendirme ve mevcut selftest'ler |
| [common](../src/ui_workspace/common) | Tipler, geometri, tampon ve yol yardımcıları |
| [commands](../src/ui_workspace/commands) | Komut çözümleme, menü ve prompt işlemleri |
| [state](../src/ui_workspace/state) | Editör durum/geçişleri |
| [tabs](../src/ui_workspace/tabs) | Sekme, odak ve bölmeler |
| [tree](../src/ui_workspace/tree), [search](../src/ui_workspace/search) | Dosya ağacı ve arama paneli |
| [widgets](../src/ui_workspace/widgets) | Hücre, panel, ikon, scrollbar ve metin girişi |
| [visual](../src/ui_workspace/visual) | Sarma, izdüşüm, hit-test, navigasyon ve seçim |
| [render](../src/ui_workspace/render), [embed](../src/ui_workspace/embed) | Belge çizimi, medya ve embed sahipliği |

## Durum ve sahiplik

`EditorState` idle, typing, selecting, prompt, menu ve split-drag varyantlarına
sahiptir. Durum ve eylemler, tahsis yapmayan nullary kind etiketli düz kayıtlardır;
yalnız etikete ait payload alanları anlamlıdır. Geçişler GC gerektiren kutular
bırakmaz. `editor_fsm_contracts` altı durum ve on bir eylemin 66 geçişini bağımsız
tabloyla 128 kez, yük verileri ve editing/modal bayraklarıyla karşılaştırır.
Ayrıca signed int min/max, -1 ve 0'dan türeyen 64 seçim payload üçlüsünü ve
split konumunun korunmasını sınar; aynı yürütücü LSan altında da çalıştırılır.
Ayrı 88 geçiş prompt/menü payload'larının dört varyantını her eylemle karşılaştırır;
durum adları da bağımsız beklentiyle korunur.
`editor_fsm_is_modal` prompt ve menü durumlarında true döndürür. Menü FSM'si
kapatma/Escape dışındaki arka plan eylemlerini zaten yok sayar; modal bilgisi
bu geçiş politikasıyla uyumludur (BUG-002 çözüldü).

`Cache`, görsel dokuları ve sahipliği kendisinde olan gömülü `Doc` nesnelerini
tutar. Embed alındığında sahiplik cache'ten çıkar, çizim/ölçümden sonra geri
konur. İsimli kapasite sınırında eski girdiler bırakılır; kapanışta bütün
belge/doku sahipleri serbest bırakılır. Embed tazeliği etkin fiziksel/VFS kaynağın
saniye/nanosaniye, boyut, cihaz ve inode bilgileri üzerinden denetlenir.
Cache isabeti dosyayı yeniden okumamalıdır; kaçırma/geçersizleştirme yükleme yapabilir.
Ölçüm ve çizim aynı belge cache'ini paylaşır; global path→yükseklik tablosu
yoktur. Blok yüksekliği ilgili hedef aralığının görsel satırlarından türetilir.
Doc'un sürümlü seyrek medya indeksi sıcak karede bütün AST taramasını önler;
görsel düğüm indeksi yalnız yerleşim yenilendiğinde kurulur.
Kanonik dosya/AST cache'i (48 Doc) ile görünüm geometrisi cache'i (128 giriş,
64 MiB) ayrıdır. Anchor aralığı, genişlik ve tam font bağlamı görünüm anahtarına
dahildir. Kaynak aynıysa farklı blok veya bölme genişliği AST'yi çoğaltmaz.
Aktif yola dönen embed döngüsü durdurulur; diğer zincirler derinlik 8 ile sınırlıdır.
Görünür kaynaklar önceliklidir; bir viewport üst/alt taşma payındaki miss'ler
4 ms esnek bütçeyle aşamalı hazırlanır. Uzak kaynaklar yüklenmez. Görünürlük
ilk tahmini yüksekliklerle belirlenir, gerçek yükseklikler gelince tekrar
değerlendirilir; üst kaynak satırı + piksel ofseti korunarak kaydırma düzeltilir.
Seçili görünüm ve bütçeye sığan görünür görünümler LRU tahliyesinden önce korunur.

Çocuk çizimleri `rend_clip_push/pop` ile ebeveyn clip'ine kesiştirilir;
embed, widget veya sekme kendi sınırını genişletip üst UI alanını boyayamaz.

`doc_resolve_anchor` boş hedefte bütün dosyayı, `^id` için tam blok kimliğini,
diğer hedeflerde tam başlık adını çözer. Çok satırlı paragraf, liste maddesi,
önceki bloğa bağlı bağımsız işaret ve başlık bölümü kaynak aralığı döndürür.
Kod çiti içindeki işaretler hedef değildir. Mevcut başlık eşleştirmesi kaynak
başlık metnine duyarlıdır; biçimlendirme/harf normalleştirmesi iddia edilmez.

Gömü arka plan ve çerçeve olmadan, solda mavi bir çubukla çizilir; metin çubuktan bir
satır yüksekliği içeridedir. Liste veya alıntı satırındaki gömünün çubuğu da bir satır
yüksekliği içeriden başlar. Liste maddesinin gömüsü madde işaretinin altındaki satıra
yerleşir (görev kutusu varsa onun altındaki satıra). Bir gömmenin satırında liste, alıntı ve
görev öneklerinden sonra başka içerik varsa gömme satır içi sayılır ve kutusu metnin altına
yerleşir; `- ![[x]]` gibi satırlar blok gömme olarak kalır (Obsidian düzeni). İlk satır dışındaki H1–H5 başlıkların üstünde ek bölüm aralığı vardır.

Satır numaraları yalnız düzenleme modunda çizilir; okuma modunda yerleri boş kalır, mod
değişince metin kaymaz. Yalnız dar pencerede okunan metin o boşluğu da kullanır.

Sayfaya basınca tek soru sorulur: noktada ne çizili (`tabs_point_on`: bağlantı, gömü, görsel,
görev kutusu ya da hiçbiri)? Açma, görevi işaretleme ve görselin sağ tık menüsü bu cevabı okur;
bunların yanındaki boşluk, aynı yükseklikte olsa da, onlardan sayılmaz. Kaynağı görünen satırın
gömüsü ve görseli çizili değildir.
Embed kutusunda düz tıklama hedef sekmesini açar/yeniden kullanır. 5 px'lik
sürükleme metin seçer ve hedef açmayı iptal eder; seçim tek kutunun hedef
aralığına sınırlandırılır. Seçim çocuk Doc caret'inden bağımsızdır; aynı dosyayı
gösteren diğer kutu vurgulanmaz. Ctrl+C görünür izdüşüm metnini mantıksal sırada
kopyalar; embed seçimi etkinken kesme/yazma/silme uygulanmaz. Sekme/ebeveyn
değiştiren kullanıcı girdisi seçim ömrünü sonlandırır. Yeni hedefe kaydırma
yerleşim hesaplandıktan sonra yapılır.
İç içe gömü ve wiki/Markdown linklerinde en içteki hedef tıklaması dış kutunun
hedefinden önce gelir. Aynı-dosya anchor'ı gömülü dosyaya aittir; Ctrl+tıklama
da aynı hedef çözümlemesini kullanır. Gezinmeden önce kaynak tazeliği doğrulanır.

`native_graphics_contracts` DejaVu Sans Mono'nun sabit metriklerini ve depodaki
Noto Naskh Arabic fixture'ını kullanır; uygulamanın seçilebilir fontu değildir.
CTest için ekran gerekir; DejaVu fixture bulunamazsa yapılandırmada açık uyarı
verilir. Test gömülü dosya/anchor/cache, kaynak tazeliği, sarma, clip pikselleri
ve seçim izolasyonunu da çalıştırır. Süresi tükenmiş iş bütçesi, takip kareleri,
uzak kaynakların yüklenmemesi, kaydırma anchor'ı ve iç içe hedef önceliği de sınanır.

## Görsel koordinatlar

Matematik bloklarının yüksekliği medya bağlama, AST görünürlük hazırlığı ve
yerleşim boyunca `doc_math_block_height` ile aynı hesaplanır; damgalama bu
ölçümü sabit 24 px'e çevirmez. Aksi halde görünür hazırlık sabit noktaya ulaşamaz.
Matematik önizlemesi sınırlı bir Unicode metin dönüşümüdür, tam TeX/MathJax veya
iki boyutlu denklem yerleşimi değildir. `math_append_preview` mevcut tampona
ekler; üst/alt indis fallback'i desteklenmeyen scalar'ın UTF8 baytlarını birlikte
taşır. `math_preview_contracts` çok baytlı karakterleri, kesik grupları ve
append sözleşmesini; grafik testler font boyutu/mod değişimi ve sıcak karede
yeniden sarma/yerleşim olmamasını denetler.

Kaynak bayt ofseti, fiziksel satır, görsel sarma satırı ve piksel koordinatı
ayrı kavramlardır. Çizim, caret, fare hit-test ve dikey hareket aynı görsel satır
verisini kullanır. Önce katlama görünürlüğü, sonra görsel izdüşüm/yerleşim hazırlanır.

**İmleç takibi.** Klavyeyle imleç hareketi (oklar, Home/End, kelime, PageUp/PageDown,
Ctrl+Home/End ve Shift'li seçim varyantları) ve metin düzenlemesi (yazma, silme, kesme, Enter,
yapıştırma, geri al/yinele, girinti, sarma, satır öneki) sekme katmanında
`doc_request_follow` ile bir sonraki karenin imleci göstermesini ister (tümünü seç ve
seçimi daraltma görünümü oynatmaz). Kare yerleşimi hazırladıktan sonra imlecin görsel
satırını `visual_caret_row` ile okur (satır y'si, satırın üst boşluğu ve satır içindeki sırası;
caret boyamasının kullandığı geometri). Satır görünümün içindeyse başka iş yapılmaz: ek
yerleşim, sarma veya şekillendirme yoktur. Dışındaysa görünüm en az miktarda kayar: satır
yukarıdaysa üst kenara, aşağıdaysa alt kenara oturur, ortalanmaz. Kayan görünümün bandı aynı
karede imleç satırına çapalanarak yeniden hazırlanır (yer tutucu satırlar şekillenir, görseller
bağlanır) ve yerleşmiş satır aynı kenara konur; arka plan kareleri üstteki satırları
şekillendirirken üst satır çapası görünümü koruduğundan ikinci bir sıçrama olmaz. Düzenlemenin eklediği, daha yerleşmemiş satır
çapa olamaz (`laid_line_from`); yeri 0 okunur ve görünüm onunla aşağı kayardı. Kabuğun
henüz yanıtlamadığı bir görsel/gömü varsa takip yanıtla çizilen kare için yeniden istenir.
PageUp/PageDown anlamını korur (imleç `page_lines` mantıksal satır gider); takip yalnız imlecin
görünmesini sağlar. Fare tekerleği, kaydırma çubuğu, pan ve gezinme geçmişi bekleyen takibi
düşürür (`doc_drop_follow`); aynı olay grubundaki bir tuşun takibi tekerleği geri almaz. Fare
tıklaması takip istemez. Okuma görünümünde caret çizilmediği için istek düşer; yatay kaydırma
yoktur (satırlar sarılır). `caret_follow_contracts` bütün hareket ve düzenleme türlerini görünümün
üst/orta/alt ve dışındaki konumlardan, katlı bölüm, dar bölme, kısa not ve yer tutuculu büyük
notla sınar; görünüm kaymayan tuşta yerleşim/sarma/şekillendirme sayaçlarının değişmediğini de
denetler.

`source_edit_conformance`, görsel fixture'lar, FSM testi ve grafik selftest birlikte
değerlendirilir. GPU çıktı ve kullanıcı etkileşimlerinin tamamı sonlu durum
testlerinden otomatik olarak kanıtlanmış sayılmaz.

## Gezinme, sekmeler, sürükle-bırak ve kısayollar

- **Dosya gezgini ve sürükle-taşıma:** Dosya ağacı `UI_TREE_ROW_HEIGHT = 28` ve
  `UI_TREE_INDENT_PIXELS = 20` yerleşimiyle dikey hizalama çizgileri çizer. Sol
  sürükleme 5 px eşik sonrası taşır: klasör üstüne, dosya satırının üst klasörüne,
  boşluğa (kasa köküne) veya açık bir belge bölmesine bırakılabilir; taşıma sonrası
  açık sekmeler ve [ui_tab_history.sats](../src/ui_workspace/tabs/ui_tab_history.sats)
  girdileri yeni yol önekiyle güncellenir. Belgede orta tuş veya `Alt+Sol`
  sürüklemesi metin/embed seçimini bozmadan dikey kaydırma panı yapar.
- **Parmak** ([touch_events.hats](../src/ui_workspace/application/private/ui/touch_events.hats)): Çekme, başladığı yerdeki şeyi
  kaydırır (`TouchAim`: not, dosya ağacı, arama sonuçları, sekme şeridi, ayarlar, birleştirme penceresi); yan panelin kenarı ile
  ayarların kaydırıcıları farenin sürüklemesi olur. Kaydırma çubukları parmakla tutulmaz. Satır satır kayan listelerde artan piksel
  sonraki çekmeye kalır. Uzun basma sağ tuşun menüsünü açar, metinde altındaki sözcüğü de seçer; basılan yer zaten seçiliyse seçim
  kalır. Seçimin iki ucunda tutamak çıkar ([touch_ends.hats](../src/ui_workspace/application/private/ui/touch_ends.hats)); 48 px'lik
  çevresinden tutulur, öbür uç yerinde durur. İki parmak not yazısını ikişer piksel büyütür ya da küçültür. Tutamaklar ancak parmak
  dokunduysa çizilir, fareyle hiç görünmez.
- **Dar pencere** ([narrow.hats](../src/ui_workspace/application/private/ui/narrow.hats)): Genişlik `UI_NARROW_BELOW`'dan (600)
  küçükse telefon düzeni kurulur; düzeni işletim sistemi değil genişlik seçer (`layout_fit`), masaüstünde daraltılan pencere de bunu
  alır. Tek not görünür. Üst çubukta yan panelin düğmesi, notun adı, okuma/düzenleme düğmesi ve notun menüsü (⋮) vardır; düğme
  gidilecek kipi gösterir (düzenlerken kitap, okurken kalem). Alt çubukta geri, ileri, ara, yeni not,
  açık not sayısı ve programın menüsü (☰) durur; sistemin klavyesi açıkken yerini biçimler alır (başlık, kalın, liste, görev,
  bağlantı, geri al). Klavyenin açıldığı, pencerenin aynı genişlikte `KEYBOARD_LEAST` (100) kadar alçalmasından anlaşılır
  (`keyboard_up`). Düğmeler ve satırlar en az `UI_TOUCH_SIZE` (48) yüksekliğindedir. Geniş düzenin yan paneli, genişliği ve ikinci
  bölmesi saklanır (`WideKept`), oturuma o yazılır, pencere genişleyince geri gelir.
  - *Notun adı* Android'de yalnız üst çubukta yazar; metnin üstündeki başlık ve çizgisi yoktur (`page_head_of`). Öbür sistemlerin dar
    penceresinde başlık durur.
    Çubuğa sığmayan ada basınca tamamı çubuğun altında açılır (`draw_whole_name`), sonraki basış ya da geri hareketi kapatır.
  - *Okunan metin* kenara dayanır: soldaki pay sağdaki kadardır (16) ve yalnız katlama okunu taşır (`text_at_edge`). Düzenlerken
    satır numaraları ve yerleri durur.
    Bölmenin değil pencerenin genişliğine bakılır; geniş pencerenin dar bölmesinde pay iki kipte de aynıdır.
  - *Yan panel* bütün pencereyi kaplar. Üstünde kasanın adı (basınca kasa seçilir) ve gezginin düğmeleri, altında "Dosyalar | Ara"
    seçimi ve ayarlar vardır. Klasörün bütün satırı klasörü açıp kapatır; açılan not paneli kapatır.
    Satıra sığmayan ad alt satırlara iner ve satırı o kadar yükselir ([tree_rows.hats](../src/ui_workspace/application/private/ui/tree_rows.hats)):
    satır sayıları bir kez ölçülür (`tree_lines`), basma ve kaydırma yükseklikleri oradan okur (`tree_row_tall`).
  - *Açık notlar* ([note_cards.hats](../src/ui_workspace/application/private/ui/note_cards.hats)) ikişerli kartlardır: ad (en çok iki satır), çarpı ve
    metnin başı (`tabs_head`, en çok 400 bayt). Etkin notun çerçevesi mavidir.
  - *Ayarlar* bulanıklık olmadan bütün pencereyi kaplar: önce bölümlerin listesi, sonra seçilen bölüm (`settings_page`).
  - *Menüler* alttan açılan sayfadır ([sheet.hats](../src/ui_workspace/application/private/ui/sheet.hats)). Alt menü sayfanın yerine geçer, üst satırı
    geri döner. Metnin menüsünde pano işlemleri tek sırada simgeyle durur. Seçim sayfanın altında kalacaksa not kayar ve seçim
    görünen alanın ortasına gelir (`sheet_moves_note`, notun son satırında da); sayfa kapanınca not eski yerine döner. Sayfanın
    üstünde nottan en az `SHEET_PAGE_LEAST` (96) piksel kalır, sığmayan satırlar kaydırılır.
- **Geri** ([back.hats](../src/ui_workspace/application/private/ui/back.hats)): Android'in geri hareketi (`NewsBack`) en son açılanı
  kapatır: alt menüden menüye, menü, pencere ya da istem (ayarlarda önce bölümden listeye), kartlar, yan panel. Sonra sekmenin
  geçmişinde bir önceki nota döner, geçmiş yoksa sekmeyi kapatır. Tek not kaldıysa program öbür uygulamaların arkasına geçer
  (`plat_go_behind`).
- **İnce kaydırma çubukları ve bölünmüş odak:** Belge ve dosya ağacı sağ
  kenarlarında `UI_SCROLLBAR_IDLE_WIDTH = 4` (üzerine gelince/sürüklenince 6 px)
  tıklanabilir ve sürüklenebilir scrollbar gösterir. Bölünmüş görünümde etkin drag,
  menü veya modal yokken fare bölme üzerine geçince odak anında güncellenir.
- **Sekme başlığı, geçmiş ve sabit sekmeler:** Her sekme `UI_TAB_FIXED_WIDTH = 160`
  genişliğindedir; taşan başlıklar `"..."` ile kısaltılır ve üzerine gelince tam
  isim açılır kutuda gösterilir. Sekmeleri doğrudan karşı bölmenin sekme şeridine
  sürüklemek canlı olarak taşır. En çok 65 536 sekme açık olur; sınırdayken yeni
  sekme açılmaz ve günlüğe yazılır. `UI_PANE_HEADER_HEIGHT = 28` yüksekliğindeki
  bölme üst şeridinde `<` / `>` geçmiş düğmeleri ve tıklanabilir sağ-hizalı path
  breadcrumb yer alır.
- **Klavye kısayolları ve geri alma düzeltmesi:** Çok satırlı geri almada oluşan
  çökme `replace_all_raw` içinde `nlines`, AST düğümleri ve görsel durumun
  yeniden kurulmasıyla giderildi. [ui_keymap.sats](../src/ui_workspace/commands/ui_keymap.sats)
  `keybindings.json` üzerinden tek tuş ve Emacs tarzı iki adımlı chord dizilerini
  (`C-x C-s`, `M-...`, `unbind`) destekler. Tablo en çok 65 536 kayıt tutar; dolu tabloya yeni
  bir dizi eklenmez ve yapılandırma reddi olarak (`keymap_full`) günlüğe yazılır.
- **Tek satırlı alanlar:** Dosya ağacındaki yeniden adlandırma alanı, yeni dosya/klasör
  adı, kasa yolu ve arama kutusu aynı satır düzenleyicisini (`edit_line`,
  [ui_menu.sats](../src/ui_workspace/commands/ui_menu.sats)) paylaşır. Seçim modeli imleç ve
  işaretin bayt konumlarıdır (`LineSelection = @{caret, mark}`, UTF-8 karakter başlarında;
  işaret imlece eşitse seçim yoktur). Buf uzunluğu tipte taşınmadığı için konumların
  `<= uzunluk` olduğu tiple kanıtlanamaz: metnin dışına düşen konum okunurken metnin sonu
  sayılır (`edit_line_caret` / `edit_line_mark`). Tuşlar editörün tuş haritasından geçer
  (`keymap_key_cmd`; `keybindings.json` değişiklikleri kutuda da geçerlidir) ve hareket, seçim
  ve silme kuralları editörle ortaktır: ikisi de aynı komutları (`cmd_caret_motion`,
  `cmd_caret_cut`) aynı çekirdekle ([caret_step.sats](../src/data_text/caret/caret_step.sats))
  çalıştırır, yalnız baytların okunduğu yer (`Doc` ya da `Buf`) ayrıdır. Sol/Sağ imleci bir UTF-8
  karakter, Ctrl+Sol/Sağ bir kelime kaydırır; Home/End ve Ctrl+Home/End başa/sona götürür; Shift
  ile aynı tuşlar işareti yerinde bırakıp kısmi seçim yapar. Shift'siz Sol seçimin başına, Sağ
  sonuna gider; Yukarı/Aşağı seçimi imlecin olduğu yerde bırakır. Yazma ve yapıştırma imlece
  eklenir, Backspace imleçten önceki, Delete sonraki karakteri, Ctrl ile önceki/sonraki kelimeyi
  siler; seçim varken hepsi seçilen aralığın yerine geçer ya da onu siler. Arapçada Sol/Sağ
  editörde ve arama kutusunda ekrandaki yöne göre yer değiştirir (`ArrowsOnScreen`), imlecini düz
  önek genişliğiyle çizen öbür kutularda metin sırasını izler (`ArrowsByText`).
  Ctrl+A tümünü seçer; Ctrl+C / Ctrl+X seçimi
  panoya koyar (seçim yokken bir şey yapmaz; kesme metni de siler); Ctrl+V panoyu ister,
  gelen metin imlece, seçimin yerine yazılır (`edit_line_paste`): baştaki ve sondaki satır
  sonları atılır, aradaki her satır sonu (CR, LF, CR LF) bir boşluk olur, öbür denetim
  baytları atılır. Metin kutudan uzunsa imleç görünür kalır: imleç görünür alanı aşınca
  metin, seçimi ve imleçle birlikte sola kayar, imleç sağ kenarda durur
  (`ui_line_edit_draw`, yalnız odaklı kutuda; odaksız kutu metnin başını gösterir). İmleci
  ve seçimi tutan tek durum klavyeyi alan alanındır (`line_sel`): bir prompt açılınca ya da
  kapanınca, arama paneli açılınca ve her fare basışından sonra imleç o anda klavyeyi alan
  alanın sonuna gelir, seçim kalmaz (`line_selection_reset`; yeniden adlandırmada mevcut ad
  dolu gelir, imleç sonda). Fareyle imleç konumlama ve sürükleyerek seçim yoktur. Yapıştırma
  isteği beklerken (`line_paste`) gelen pano metni belgeye değil o anda klavyeyi alan alana
  gider; arama kutusunda arama yenilenir. Sözleşme: `line_edit_contracts`.
- **Arama kutusu büyür** ([query_box.sats](../src/ui_workspace/search/query_box.sats)): sorgu notun
  satır kaydırmasıyla bölünür (`visual_text_rows`: aynı kırılma noktaları, satır planları, imleç
  yeri, sağa yaslı Arapça satır) ve kutu satır sayısı kadar aşağı büyür, altındaki her şey onunla
  iner. En çok 5 satır görünür (`QUERY_ROWS_MAX`) ve panelde bir sonuç satırına yer kalmayacaksa daha
  erken durur (`search_geometry_ex`); fazlası imleç görünecek kadar kayar, odaksız kutu metnin
  başını gösterir. Yukarı/Aşağı (Shift ile seçerek) imleci aynı hizada komşu satıra götürür, ilk ve
  son satırda yerinde bırakır (`query_vertical`). Enter satır açmaz, arar. Öbür kutular tek satırdır.
  Sözleşme: `query_box_contracts`, `search_geometry_contracts`.
