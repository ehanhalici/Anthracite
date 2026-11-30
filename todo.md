# Anthracite — alınan kararlar

Bu belge projede verilmiş kararları ve gerekçelerini toplar. Yapılan işlerin ayrıntısı git geçmişinde.
Son güncelleme: 2026-11-30.

## Temel hedefler

- **Önce CPU, sonra bellek.** Uygulama işlemciyi olabildiğince az yormalı. Bunun için bellekten taviz verilebilir. Bir bellek tasarrufu, CPU'yu yavaşlatmıyorsa kabul edilir; bellek yine de boşa harcanmaz.
- **Bellek arena üzerinden.** Tüm ATS ayırmaları iş parçacığı başına çalışan arenaya gider (2 MiB segmentler, boyut sınıfları). Amaç işletim sistemine gidişi ve parçalanmayı azaltmak. Arena bellek kullanımını artırır; bu kabul edildi.
- **Güvensiz mekanizma yok.** `$UN`, `castfn`, `praxi` kullanılmaz, yeni `airlock_nat` eklenmez. C kodu yalnız X11, GL, dosya sistemi ve bellek çekirdeği içindir; yeni C mantığı yazılmaz. Lint kapıları bunu denetler.
- **İspatlanamayan yerler izole.** Dış girdi Ingress katmanından geçer. Doğrulanamayan değerler `airlock_*` ile alınır ve çalışma zamanında denetlenir. Geçersiz değer sessizce varsayılana dönmez; `status=rejected reason=... fallback=...` logu ile reddedilir.

## Çalışma kuralları

- **Testler yalnız Xephyr `:5` ekranında** (i3 3. çalışma alanı) koşar, kullanıcının masaüstü `:0`'da asla koşmaz.
- **Commit mesajları Türkçe**, ortak yazar satırı yok. Push yalnız kullanıcı isterse.
- **Kullanıcı verisine dokunulmaz.** `~/.config`'e yazılmaz; denemeler `ANTHRACITE_CONFIG_DIR` ile bir kopya üzerinde yapılır. `obsidian_notlar` kasası salt okunurdur.
- **Perf bütçeleri** (`tests/performance/perf_budget.py`) yalnız düşer. Yükseltmek gerekirse gerekçesi yazılır.
- **Test beklentileri değişmez.** Bir test uyarlanırsa aynı özelliği sınamaya devam etmelidir.
- **Muafiyet listeleri büyümez.** Sonlanmayan döngü, sınırlı özyineleme ve Ingress muafiyet listelerine satır eklenmez.

## Paralellik kararı

İş tek çekirdekte bütçesini karşılıyorsa iş parçacıklarına bölünmez; bu aşırı mühendisliktir. Ölçüm (2026-11-28):

- **Satır kırma:** büyük notlarda paralel daha hızlı, ama 4 iş parçacığının üstünde kazanç yok. Otomatik havuz en fazla 4 worker. `ANTHRACITE_WORKERS` ile değiştirilebilir.
- **Arama:** sıralı olarak 1,8 ms; paralel daha yavaş. Varsayılan sıralı, `ANTHRACITE_PARALLEL_SEARCH=1` ile açılır.
- İş parçacıklarının yazdığı veri iş parçacığı başına kopya olarak tutulur. Salt okunur veri, yazılan bir alanla aynı önbellek satırını paylaşmıyorsa ortak olabilir.

## Ürün kararları

- **Satır içi gömme:** bir gömmenin satırında liste, alıntı ve görev öneklerinden sonra başka içerik varsa gömme satır içi sayılır. Kutusu metnin altına yerleşir. `- ![[x]]` gibi satırlar blok gömme olarak kalır; gömü, madde işaretinin (görev kutusunun) altındaki satırdan başlar (Obsidian düzeni).

## Açık konular

- Glif kodunda 187 `~1` nöbetçi değeri var. Bunlar tipte değil, değerle taşınan "yok" anlamı.
- CFF alt program indeksi ve GPOS lookup haritasında birkaç çalışma zamanı denetimi ispata çevrilebilir.
- `ANTHRACITE_ARENA*` ortam değişkenleri `main`'den önce okunuyor; Ingress'ten geçirmek tasarım ister.
- İbranice ve Devanagari için yedek yazı yüzü yok; emoji ten tonu kutu olarak çıkıyor.
- sol menu dosya adini degistir dedigimde kisa yollari desteklemiyor, mesela ctrl+a v x gibi seyler yok, bu sayede hepsini secip silemiyorum

## Dallar

- **Ana geliştirme dalı:** `ats2-purity-gate`.
- **Saklanan deneme dalları:** `f5-gpos-cov7`, `f5-cov7b`, `wave8-cov`, `wave8-perf`, `wave8b`.
- **Kullanıcı dalları:** `v2`, `ats2-kernel-parallel`, `dev/elegant-antonelli-eb426a`.
- `.claude/worktrees/` altındaki günlük dosyaları geliştirme için tutulur ve git'e girmez.
