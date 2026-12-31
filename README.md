<img src="icon/anthracite.svg" width="112" align="right" alt="Anthracite'ın simgesi: kesilmiş bir antrasit taşı">

# Anthracite

Anthracite, Linux, Windows ve Android için yazılmış yerel bir **Markdown not alma editörüdür**.
Tarayıcı motoru, Electron ya da GTK/Qt gibi bir arayüz çatısı kullanmaz; pencereyi
X11/GLX ile açar, her şeyi OpenGL ile kendisi çizer. Hedefi hızlı açılan, boşta
neredeyse hiç işlemci harcamayan ve büyük notlarla dolu klasörlerde de akıcı kalan
sade bir editör olmaktır.

## Amaç

- Markdown dosyalarını yazmak, düzenlemek ve bir klasörü (vault) not defteri gibi
  gezmek.
- Sekmeler, bölünmüş görünüm, dosya ağacı, belge içi katlama ve vault genelinde
  arama.
- Görsel (PNG/BMP/JPEG) gömme, çok dilli metin (Unicode, çift yönlü metin, Arapça
  bağlamsal şekillendirme) ve gerçek font şekillendirme desteği.
- Bunların hepsini mümkün olan en az dış bağımlılıkla sağlamak.

## Sistem tasarımı

Anthracite [ATS2/Postiats](http://www.ats-lang.org/) ile yazılmıştır. ATS2'nin
bağımlı ve doğrusal (linear) tipleri sayesinde bellek sahipliği, tampon sınırları ve
durum geçişleri gibi kurallar mümkün olduğunca çalışma zamanında değil, **derleme
sırasında** denetlenir. Çöp toplayıcı yoktur; bellek sahipliği tiplerle açıkça
taşınır.

Bağımlılık anlayışı: ihtiyaç duyulan şey, işletim sisteminin sunmak zorunda olduğu
şey değilse projenin içinde yazılır.

| Alan | Dışarıdan alınan | Projenin kendisinin yazdığı |
|---|---|---|
| Pencere / girdi | X11 (`libX11`, `libXext`) | Olay döngüsü, pano, odak ve bölme yönetimi |
| Çizim | OpenGL (`libGL`) | Arayüz bileşenleri, metin ve görsel çizimi |
| Metin | – | UTF-8, Unicode özellikleri, normalizasyon, satır/kelime sınırları, bidi |
| Font | – | TTF/OTF (SFNT) ayrıştırma, GSUB/GPOS şekillendirme, rasterleştirme, glif atlası |
| Görsel | – | PNG, BMP ve JPEG çözücüleri |
| Markdown | – | Ayrıştırıcı, sözdizimi ağacı (AST), düzenleme/geri alma, katlama, yerleşim |
| Arama | – | Vault geneli, kareler arasında ilerleyen literal arama |

Yani FreeType, HarfBuzz, ICU, bir görsel kütüphanesi ya da bir GUI toolkit'i yoktur.
Gerçekte bağlanılanlar yalnızca `libm`, X11 ve OpenGL'dir. C ile yazılmış küçük
kısımlar (sistem çağrıları, X11/GL köprüsü) denetlenen bir FFI sınırının arkasında
tutulur. `vendor/` altındaki `stb` yalnızca testlerde karşılaştırma ölçütü olarak
kullanılır, uygulamaya girmez.

Editörün ve arayüzün tek yazı tipi IBM Plex Mono'dur (`vendor/fonts/ibm-plex-mono`,
SHA-256 ile sabitlenmiş); dört yüzü (Regular, SemiBold, Light Italic, Light) derleme
sırasında çalıştırılabilir dosyanın içine gömülür, çalışırken ayrı bir yazı tipi dizini
gerekmez.

Kaynak ağacı konuya göre bölünmüştür (`src/data_text`, `data_font`, `data_ast`,
`data_image`, `gfx`, `win`, `os`, `core_runtime`, `ui_workspace`, `search`, her birinin arka uçları,
`config`). Ayrıntılar için [docs/README.md](docs/README.md) dizinine bakın.

## Derleme

Gereksinimler [`shell.nix`](shell.nix) içinde tanımlıdır (ATS2, Clang, lld, CMake,
X11, OpenGL):

```sh
nix-shell
./compile.sh -r    # Release derle ve çalıştır
./compile.sh -d    # Debug derle ve çalıştır
```

İkinci söz neyle çizileceğini, üçüncüsü pencere sistemini seçer: `./compile.sh -r [gl|cpu|musl] [x11|wayland]`.
`musl`, işlemciyle çizen programı kitaplık, yazı tipi ya da veri dosyası istemeyen tek dosya olarak derler; ortamını
[`musl.nix`](musl.nix) ile kendisi açar. Dosya başka bilgisayara gidecekse işlemcisi de söylenir:
`./compile.sh -r musl wayland --march x86-64-v3`. Verilmezse program bu makinenin işlemcisi içindir.
64 bitlik her işlemci için `--march x86-64` yazılır. İşlemcisi söylenen program yazı tiplerini ve tablolarını hep içinde taşır.

`./compile.sh -r dx win` ekran kartıyla (Direct3D 11), `./compile.sh -r cpu win` işlemciyle çizen Windows programını tek `.exe`
olarak derler (`build-dx-win32/`, `build-cpu-win32/`) ve burada Wine ile açar; ortamını [`windows.nix`](windows.nix) ile kendisi
kurar, `~/.wine`'a dokunmaz. Windows 10 ve sonrası içindir; başka bilgisayara gidecek `.exe` de
`--march x86-64-v3` ister. Şimdilik yalnız Wine'da sınandı.

`./compile.sh -r gl android` Android 8 ve sonrası için APK üretir (`build-android-app-arm64-v8a/anthracite.apk`) ve `adb` tek bir
aygıt görüyorsa ona kurup açar. Emülatör için başına `ANTHRACITE_ANDROID=x86_64` yazılır. Ortamı [`android.nix`](android.nix) ile
kurulur, Android SDK lisansının kabul edilmiş olmasını ister; SDK `~/.android`'de değilse yeri `ANTHRACITE_SDK` ile verilir.

**Simge ve yayın.** Simge çizilmez, hesaplanır: [`icon/make_icon.py`](icon/make_icon.py) on yedi düzlemin kestiği taşı ve ışığını
bulur, `.svg`, `.ico`, `.png` ve Android dosyalarını yazar. Linux'ta programı simgesiyle menüye arşivdeki `simge_kur.sh` ekler.
Yayımlanan paketleri [`tools/release/build.sh`](tools/release/build.sh) derler, [`tools/release/pack.py`](tools/release/pack.py)
arşivler. APK'nın imza anahtarı depoda değildir; `ANTHRACITE_KEY` onun klasörünü gösterir.
Uygulama yapım aşamasındadır: notlar ortak bir klasörden ya da uygulamanın kendi klasöründen açılır,
ekran klavyesiyle yazılır. Arayüz henüz masaüstününkidir.

Programın testleri Android'in C kitaplığıyla ve işlemcisiyle bu makinede koşar:

```sh
nix-shell android.nix --argstr abi arm64-v8a
cmake -S . -B build-android-arm64 -DANTHRACITE_ANDROID=arm64-v8a -DANTHRACITE_BACKEND=cpu -DANTHRACITE_WINDOW=wayland
cmake --build build-android-arm64 --target check-build --parallel "$(( $(nproc) / 2 ))"
ctest --test-dir build-android-arm64 --output-on-failure -LE graphics
```

`compile.sh` kalan argümanları doğrudan editöre geçirir. Testler için:

```sh
cmake --build build --target check-build --parallel "$(( $(nproc) / 2 ))"
ctest --test-dir build --output-on-failure -LE graphics
```

(`graphics` etiketli testler çalışan bir X11/GLX ekranı ister, örn. Xvfb.)

ATS2 saflık kapısı (`$UNSAFE`, aksiyom, jokerli eşleme, metriksiz özyineleme,
boundary dışı C vb. yasakları; ayrıntı [geliştirme kurallarında](docs/skill.md))
her commit'te çalışır. Klon başına bir kez etkinleştirin:

```sh
git config core.hooksPath .githooks
python3 tools/lint/ats_purity.py --all    # elle tüm ağacı denetler
```

## Daha fazlası

[Sistem tanımı](docs/tanim.md) · [Mimari dizini](docs/README.md) ·
[Geliştirme kuralları](docs/skill.md) · [Bilinen sorunlar](docs/olasi_hatalar.md)
