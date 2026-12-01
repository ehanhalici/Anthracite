#!/usr/bin/env python3
"""ATS2 paranoyak ispat denetçisi: kanıtın kapsamadığı HER yeri alarm olarak raporlar.

ats_purity.py bir kapıdır: izin listeleri, ratchet'ler ve gerekçe yorumlarıyla yalnızca
yeni ihlalleri reddeder. Bu araç ise hiçbir şeyi affetmez. İzin listesindeki, gerekçeli,
sınır dosyasındaki ya da donmuş sayının altındaki her yeri yine bildirir ve yanına
etiketini yazar ({izinli}, {gerekçeli}, {sınır}, {test} ...). Yanlış alarm (false positive)
beklenir; ayıklamak insanın işi. Iskalamamak aracın işi.

Kapsama güvencesi:
  1. ats_purity'nin TÜM kuralları (gate.RULES; yalnız HEAD'e bakan ATS035 hariç) boş izin
     listesi ve sıfır ratchet ile içeride çalıştırılır: kapının bildiği hiçbir ihlal kaçmaz (PX00).
  2. Üstüne satır bazlı paranoyak kurallar (PX01-PX45) eklenir: kapının saymadığı ya da
     yalnızca dosya/modül bazında saydığı kalıplar tek tek bulunur.
  vendor/ altındaki üçüncü taraf kaynaklar taranmaz (yalnız yol olarak açıkça verilirse).

Kullanım:
  ats_paranoid.py --all                  bütün izlenen ağaç
  ats_paranoid.py --staged               commit'e girecek değişen satırlar (git hook)
  ats_paranoid.py yol/dosya.dats ...     yalnızca bu dosyalar
  ats_paranoid.py --explain PX14         bir kuralın uzun açıklaması
  ats_paranoid.py --list-rules           kural tablosu
  --min KRİTİK|YÜKSEK|ORTA|BİLGİ        bu seviyenin altını gizle (varsayılan: hepsi)
  --rule PX14                            yalnızca bu kurallar
  --summary                              yalnızca sayım tablosu
  --strict                               alarm varsa çıkış kodu 1

Çıktı: [SEVİYE] KOD yol:satır:sütun mesaj {etiketler}, altında kaynak satırı.
"""

from __future__ import annotations

import argparse
import collections
import dataclasses
import os
import pathlib
import re
import subprocess
import sys
import tomllib

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ats_purity as gate  # noqa: E402

ROOT = gate.ROOT
SEVERITIES = ["KRİTİK", "YÜKSEK", "ORTA", "BİLGİ"]

# code -> (seviye, kısa başlık, uzun açıklama)
RULES: dict = {
    "PX00": ("YÜKSEK", "ats_purity ihlali (izin listesi ve ratchet olmadan)",
             "Kapının kendi kuralı (ATS0xx) izin listesi, sınır dosyası, [[nonterminating]] / "
             "[[bounded_recursion]] listesi ve donmuş sayılar boşaltılarak çalıştırıldı. Kapı bu "
             "yeri gerçek yapılandırmayla kabul ediyorsa etiket {izinli} olur: bu bilinçli bir "
             "istisnadır, ama yine de ispatın dışında kalan bir yerdir."),
    "PX01": ("KRİTİK", "$UN / $UNSAFE / unsafe.sats",
             "Tip sistemi bütünüyle atlanıyor: derleyici bu ifadenin tipine, doğrusallığına ve "
             "indeksine artık bakmıyor. Bu satırın doğruluğu yalnızca yazarın sözüne dayanır. "
             "Düzeltme: değeri tipli bir okuyucudan (airlock_int + test) geçir ya da opak sahibin "
             "içinde ispatla."),
    "PX02": ("KRİTİK", "aksiyom / denetimsiz dönüşüm (castfn, praxi, castvwtp, gövdesiz prfun)",
             "İspatsız kabul edilen bir önerme ya da derleyicinin denetlemediği bir tip dönüşümü. "
             "Yanlışsa ondan türeyen her ispat çöker (false'tan her şey çıkar). Düzeltme: prfun'u "
             "primplement ile ispatla, castfn yerine gerçek bir dönüşüm fonksiyonu yaz."),
    "PX03": ("YÜKSEK", "assume: soyut tipin gerçeklenmesi",
             "Soyut tipin içi burada açılıyor. Bu dosyada tipin değişmezleri derleyici tarafından "
             "değil, yazar tarafından korunur. Onaylı sahiplerden biri olsa bile ({izinli}) "
             "buradaki her fonksiyon değişmezi elle korumak zorunda."),
    "PX04": ("YÜKSEK", "indeks kaldırma/düşürme (g1ofg0, g0ofg1)",
             "g1ofg0 bir değere indeks kazandırır (kanıtsız ise yalan söyler), g0ofg1 indeksi "
             "atar (sonraki kod artık bilgiyi kullanamaz). Airlock dışında her kullanım ya "
             "kanıtsız bir iddia ya da kaybolan bir kanıttır."),
    "PX05": ("ORTA", "işaret/genişlik dönüşümü (int<->uint, int<->size)",
             "Negatif int uint'e çevrilince sarar, büyük uint int'e çevrilince negatif olur. "
             "Dönüşümün öncesinde değerin aralığı ispatlanmıyorsa sonuç sessizce yanlıştır."),
    "PX06": ("KRİTİK", "kapsamsız eşleşme (case, case-, val-, çürütülebilir val)",
             "Eksik dal çalışma zamanında eşleşme hatasıyla çöker; derleyici bunu ispat "
             "olarak kabul etmez. case+ / val+ kullan, her kurucuyu yaz."),
    "PX07": ("YÜKSEK", "her şeyi yutan dal (| _ =>, | x =>)",
             "Joker dal yeni bir kurucu eklendiğinde derleyicinin uyarmasını engeller; yeni durum "
             "sessizce bu dala düşer. Her kurucuyu ayrı ayrı yaz."),
    "PX08": ("KRİTİK", "satır içi C bloğu (%{ ... %})",
             "Bu bloğun içi ATS tip denetiminin tamamen dışında. Bellek güvenliği, sınırlar, "
             "sonlanma: hiçbiri ispatlanmıyor. Sınır dosyasında olsa bile ({sınır}) bu bir "
             "güven noktasıdır."),
    "PX09": ("YÜKSEK", "C bağlaması (mac#, ext#, sta#, $extval, $extype, extern val/var)",
             "ATS tarafındaki imza C tarafının gerçek davranışını ispatlamaz; imza yalan "
             "söyleyebilir (dönüş aralığı, doğrusallık, yan etki). Her bağlama dondurulmuş C "
             "sınırının bir parçasıdır ve elle doğrulanmalıdır."),
    "PX10": ("KRİTİK", "tipli kontrol/bellekten kaçış ($extfcall, $effmask, $raise, try, exception, while, for, ptr0_get)",
             "Etki sistemi maskeleniyor, istisna fırlatılıyor, döngü sonlanma metriği olmadan "
             "dönüyor ya da ham işaretçi okunuyor: bunların hiçbiri tiplerle izlenmez."),
    "PX11": ("YÜKSEK", "sonlanma metriği olmayan özyineleme",
             "Fonksiyonun sonlandığı ispatlanmıyor (.<...>. yok). [[nonterminating]] listesinde "
             "olsa bile ({listede}) sonlanma yalnızca iddiadır. Düzeltme: azalan bir doğal sayı "
             "metriği ekle."),
    "PX12": ("ORTA", "kuyruk olmayan özyineleme (yığın büyür)",
             "Her çağrı yığına çerçeve ekler; derinlik girdiye bağlıysa yığın taşar. "
             "[[bounded_recursion]] listesindeki derinlik sınırı yalnızca iddiadır ({listede})."),
    "PX13": ("YÜKSEK", "çalışma zamanı çöküşü / daraltma (airlock_nat, nat_ix, assert, abort, exit, *_die, *_failed())",
             "Bir değişmez kanıtlanmak yerine çalışma zamanında denetleniyor ve tutmazsa program "
             "duruyor (ya da sonuç atılıyor). Bu bir ispat değil, bir sigortadır. Düzeltme: "
             "indeksi tipte taşı ya da hatayı görünür bir sonuç olarak döndür."),
    "PX14": ("YÜKSEK", "kırpma / en yakın değere çekme (imax, imin, max, min, checked_*, stored_*, if x<0 then 0)",
             "Aralık dışı bir değer sessizce geçerli bir değere çevriliyor. Değer neden aralık "
             "dışına çıktı sorusu kayboluyor; hata başka yerde yanlış sonuç olarak ortaya çıkar. "
             "(* clamp: *) gerekçesi olsa bile ({gerekçeli}) gerekçenin doğru olduğu "
             "ispatlanmıyor."),
    "PX15": ("ORTA", "çalışma zamanı indeks denetimi (airlock_below/word/span, bufn_index, slot_check)",
             "İndeks tipte kanıtlanmadığı için çalışma zamanında sınanıyor. Doğru ama ispat "
             "değil: başarısız dalın ne yaptığına bak."),
    "PX16": ("ORTA", "dinamik Buf ofseti (buf_get/set, bv_*, field_*)",
             "Ofset int olarak geliyor; erişimin sınır içinde olduğu tipte kanıtlanmıyor, "
             "çalışma zamanında denetleniyor ya da sıfır dönüyor. BufN ve kanıtlı indeks kullan."),
    "PX17": ("YÜKSEK", "atılan sonuç (seen_*, val _ =, ignoret)",
             "Bir fonksiyonun sonucu (çoğu zaman bir durum ya da hata kodu) kullanılmadan "
             "atılıyor. Hata sonuçları atılamaz. Gerekçe yorumu olsa bile ({gerekçeli}) atılan "
             "değerin gerçekten önemsiz olduğu ispatlanmıyor."),
    "PX18": ("YÜKSEK", "hata kurucusu sabit değere eşleniyor (| ~XRejected(e) => 0)",
             "Hata dalı bir sabite (0, 1, true, (), ~1) çevriliyor ve hata yükü (e) "
             "kullanılmıyor: sessiz varsayılan. Testlerde ({test}) çoğu zaman bilinçli hata "
             "sayımıdır; src'de hata kaybıdır."),
    "PX19": ("ORTA", "açık yüzde çıplak int (dönüş ya da adlı tür takma adı)",
             "Dönüş tipi int: çağıran değerin aralığı hakkında hiçbir şey bilmiyor. ScreenX, "
             "ByteOffset, StoredWord gibi adlı türler yalnızca belgedir, çözücü için düz int'tir "
             "({adlı-tür})."),
    "PX20": ("BİLGİ", "~1 nöbetçisi",
             "Bir 'yok' durumu sayıyla kodlanıyor. Dönüş tipi bunu ayırmıyorsa (aralık tipi ya da "
             "datatype değilse) çağıran nöbetçiyi geçerli bir değer gibi kullanabilir."),
    "PX21": ("BİLGİ", "açık yüzde düz int parametre",
             "Parametrenin ön koşulu (negatif olmama, sınır) tipte yazılı değil; fonksiyon içeride "
             "denetliyor ya da varsayıyor."),
    "PX22": ("BİLGİ", "indeks kaybeden düz aritmetik (iadd, isub, imul, idiv, imod)",
             "src/common.hats içindeki bu yardımcılar düz int döner: indeksli girdinin bilgisi "
             "sonuçta kaybolur, isub negatif olabilir."),
    "PX23": ("BİLGİ", "taşma ispatlanmıyor (imul, *, <<, ishl)",
             "Çözücü tamsayıları matematiksel kabul eder; C'de int taşar. Çarpma ve kaydırmanın "
             "sonucu sınır içinde mi, tipte yazılı değil."),
    "PX24": ("BİLGİ", "sıfıra bölme ispatlanmıyor (/, mod, idiv, imod, %)",
             "Bölenin sıfır olmadığı tipte yazılı değilse çalışma zamanında çöker ya da tanımsız "
             "davranır."),
    "PX25": ("ORTA", "yükü olan doğrusal olmayan datatype",
             "GC olmadan kutular sızar ve aynı değer iki kez kullanılabilir. datavtype ya da "
             "düz kayıt kullan. İzin listesinde olsa bile ({izinli}) sızıntı ispatlanmıyor."),
    "PX26": ("YÜKSEK", "ham C bellek erişimi (mem_byte, mem_ptr_at, ptr_string ...)",
             "Adres ve uzunluk tipte bağlı değil; taşma ve kullanım-sonrası-serbest "
             "ispatlanmıyor. Sahip modülde olsa bile ({izinli}) burası güven noktasıdır."),
    "PX27": ("ORTA", "kapanış / lambda (lam, llam, fix, cloref, cloptr)",
             "Kapanış öbekte ayrılır; cloref GC'siz ortamda sızar, cloptr serbest bırakılmalıdır. "
             "Yakalanan doğrusal değerlerin akışı zor izlenir."),
    "PX28": ("ORTA", "değişebilir global durum (üst düzey var, ref)",
             "Global durum fonksiyon imzalarında görünmez; etkiler tiplerle izlenmez."),
    "PX29": ("BİLGİ", "int türlü indeks niceleyicisi ({n:int}, [n:int])",
             "İndeks negatif olabilir. Uzunluk, sayı ya da ofsetse nat olmalı."),
    "PX30": ("ORTA", ".dats içinde extern bildirimi",
             "Fonksiyon açık .sats yüzünü atlayarak bildiriliyor: imza ile gerçekleme arasındaki "
             "uyum yüz düzeyinde denetlenmiyor, başka modüle gizli kapı açılabilir."),
    "PX31": ("YÜKSEK", "testi zayıflatan kalıp (test_miss(true), errors := 0, sabit 0 dönen sözleşme)",
             "Testin hata sayısı bir değişikliği yansıtmayacak biçimde sabitleniyor ya da "
             "sıfırlanıyor. Test geçer ama hiçbir şey denetlenmez."),
    "PX32": ("KRİTİK", "C kaynağı (ispatın tamamen dışında)",
             "Bu dosyanın tamamı ATS tip denetiminin dışında. Dosya düzeyinde bir alarm; "
             "altındaki PX33 alarmları en riskli satırları gösterir."),
    "PX33": ("YÜKSEK", "C içinde riskli yapı (döngü, malloc/free, mem*/str*, dönüşüm, işaretçi aritmetiği)",
             "Sınır, sızıntı, taşma ve kullanım-sonrası-serbest yalnızca gözle doğrulanabilir."),
    "PX34": ("YÜKSEK", "kapı yapılandırmasında istisna (ats_purity.toml)",
             "Her istisna satırı (assume sahibi, sınır dosyası, [[nonterminating]], "
             "[[bounded_recursion]], eski C döngüsü, ratchet tablosu, ...) kapının bilerek "
             "kapattığı bir gözdür. Yeni eklenen her satır yeni bir ispat açığıdır."),
    "PX35": ("BİLGİ", "kanıt silme / tip gösterme kalıntısı ($showtype, prval ... = $UN)",
             "Hata ayıklama kalıntısı ya da ispat adımı yerine kabul."),
    "PX36": ("ORTA", "doğrusal kaynağın elle serbest bırakılması dışında tüketimi (__free, ptr_free, free@)",
             "Doğrusal değer sahip modül dışında tüketiliyor; çift serbest bırakma ya da sızıntı "
             "tipte değil yazarın dikkatinde."),
    "PX37": ("ORTA", "gösterici / ham ptr tipi (ptr, ptr0, Ptr, the_null_ptr, ptr_null)",
             "Ham işaretçinin ne gösterdiği, geçerliliği ve ömrü tipte yok."),
    "PX38": ("BİLGİ", "sessiz varsayılan dalı (else 0, else ~1, else false, else ())",
             "Koşulun başarısız dalı sabit bir değer üretiyor. Bu bir hata durumuysa çağıran "
             "bunu geçerli bir sonuçtan ayıramaz."),
    "PX39": ("YÜKSEK", "ratchet sayısı arttı (dosya bazında)",
             "Bu dosyada bir kuralın alarm sayısı HEAD'e göre arttı. Yeni alarm değişen satırlarda "
             "görünmüyorsa (ör. bir satır silinince başka bir yer açığa çıktıysa) burada yakalanır."),
    "PX40": ("BİLGİ", "termination / doğrusallık dışı özel işaretler (#pragma, ATS_DYNLOADFLAG, $tempenver)",
             "Derleyici davranışını değiştiren işaretler: ispatın kapsamını daraltabilir."),
    "PX41": ("YÜKSEK", "atlanan / devre dışı / ters çevrilmiş test (SKIP, DISABLED, WILL_FAIL)",
             "Test çalışmadan geçmiş sayılıyor ya da başarısızlığı başarı sayılıyor. Atlanan bir "
             "test hiçbir şeyi denetlemez; koşul (ör. loadavg) her zaman tutarsa test hiç koşmaz."),
    "PX42": ("YÜKSEK", "denetim aracı / hook / test tanımı değişiyor",
             "Kapı, paranoyak denetçi, git hook'u ya da ctest tanımları değişiyor. Bir denetimi "
             "gevşetmenin en kolay yolu denetçiyi değiştirmektir: farkı satır satır oku."),
    "PX43": ("BİLGİ", "TODO / FIXME / HACK / geçici notu",
             "Yazarın kendisinin eksik ya da geçici dediği bir yer: ispat ya da davranış "
             "tamamlanmamış olabilir."),
    "PX44": ("YÜKSEK", "ingress dışından dış dünyaya erişim (ham yüz ithali)",
             "Dosya sistemi, X11 olayları, ortam/argüman ya da saat yüzü src/ingress dışında içe "
             "alınıyor: dış girdi Ingress yetkisi olmadan, ispatlı tipe çevrilmeden çekirdeğe "
             "giriyor. tools/lint/ingress.toml tablosunda olsa bile ({taşınacak}) bu bir açıktır."),
    "PX45": ("BİLGİ", "sıcak modülde büyük kayıt değerle geçiyor",
             "Glif/OpenType/visual modüllerinde büyük bir kayıt (GlyphRunMeta, GlyphCore, GlyphView, "
             "VisualKey, OtCoverageBoundOf, ...) & ya da ! olmadan değerle alınıyor: her çağrıda (kuyruk "
             "özyinelemesinde her turda) kopyalanır. Kural 9/10 ve todo §4.2 (F4): yalnız okunan alanları "
             "geçir ya da referansla (&, @ + fold@) oku. Sayısı yalnız düşer (dosya başına artış PX39)."),
}

@dataclasses.dataclass(frozen=True)
class Alarm:
    path: str
    line: int
    col: int
    code: str
    message: str
    tags: tuple = ()

    @property
    def severity(self) -> str:
        return RULES[self.code][0]


# --------------------------------------------------------------------------
# Yapılandırma: gerçek kapı ve bütün istisnaları boşaltılmış paranoyak kapı
# --------------------------------------------------------------------------

def real_config() -> gate.Config:
    return gate.Config.load(gate.CONFIG)


def empty_config(real: gate.Config) -> gate.Config:
    return gate.Config(
        assume={}, airlock_files=[], boundary_files=[], die_owner="",
        c_files=[], legacy_c_loops={}, c_loop_free=[], root_inline_c=[],
        nonterminating=[], payload_datatypes={}, raw_memory_files=[], bounded_recursion=[],
        dynamic_offsets={}, runtime_checks={},
        ratchets={key: {} for key in gate.RATCHETS},
    )


# --------------------------------------------------------------------------
# Kalıplar
# --------------------------------------------------------------------------

def rx(p: str) -> re.Pattern:
    return re.compile(p)


P = {
    "PX01": rx(r"\$UNSAFE\b|\$UN\b"),
    "PX02": rx(r"\b(?:castfn|praxi|castvwtp\w*|\$solver_assert|\$UN\.cast\w*)\b"),
    "PX03": rx(r"\bassume\s+[A-Za-z_]\w*"),
    "PX04": rx(r"\b(?:g1ofg0|g0ofg1)\w*"),
    "PX05": rx(r"\b(?:g[01]int2uint|g[01]uint2int|g[01]int2float|i2sz|sz2i|i2u|u2i|int2uint|uint2int|"
               r"int2size|size2int|g[01]ofg[01]_\w+|\w+_of_int|int_of_\w+|u2c|c2u|i2c|c2i|"
               r"int2char|char2int|uint2char|char2uint|g0int2uint_int_uint|g0uint2int_uint_int)\b"),
    "PX06": rx(r"\bcase-|\bcase\b(?![+\-])|\bval-|\bval\s+~?(?=[A-Z][A-Za-z0-9_]*\s*\()"),
    "PX10": rx(r"\$extfcall\b|\$extmcall\b|\$effmask\w*|\$vcopyenv\w*|\$raise\b|\btry\b|\bexception\b"
               r"|\bwhile\*?\b|\bfor\*?\b|\bptr0_(?:get|set)\b|\bptr_(?:get|set)0\b|\$ldelay\b|\$delay\b"),
    "PX09v": rx(r"\$ext(?:val|ype|ype_struct|kind)\b|\bextern\s+(?:val|var)\b"),
    "PX13": gate.ABORT_CALL,
    "PX14": rx(r"(?<!fun )(?<!fn )\b(?:imax|imin|max|min|abs|iabs|clamp\w*|checked_\w+|stored_(?:nat|ref)\w*|saturat\w*)\s*\("
               r"|\bif\s+[^\n]{0,80}?(?:<|<=|ilt\(|ile\()[^\n]{0,40}?\bthen\s+0\b"
               r"|\bif\s+[^\n]{0,80}?(?:>=|ige\(|>\s*~?1|igt\()[^\n]{0,60}?\belse\s+(?:0|1|~1)\b"),
    "PX15": gate.RUNTIME_CHECK,
    "PX16": gate.DYNAMIC_OFFSET,
    "PX17": rx(r"(?<!fun )\bseen_\w+\s*\(|\b(?:pr)?val\s+_\s*=|\bignoret\b|\b(?:pr)?val\s+_\s*:"),
    "PX18": rx(r"~?\s*[A-Z]\w*(?:Rejected|Error|Failed|Failure|Missing|None|Invalid|Malformed|Overflow|"
               r"Capacity|Domain|Truncated|Short|Bad|Empty|Absent|Unknown)\w*\s*(?:\([^()]*\))?\s*=>\s*"
               r"(?:~?\d+[uUlL]*|true|false|\(\)|~1)\s*(?=$|\||\n|end\b|\))"),
    "PX20": rx(r"~1\b"),
    "PX22": rx(r"(?<!fun )\b(?:iadd|isub|imul|idiv|imod|ineg)\s*\("),
    "PX23": rx(r"(?<!fun )\bimul\s*\(|(?<=[\w)\]])\s*\*\s*(?=[\w(~])|<<|\bishl\w*\s*\(|\bg[01]int_asl\w*|\bmul_\w+\s*\("),
    "PX24": rx(r"(?<!fun )\b(?:idiv|imod)\s*\(|(?<=[\w)\]])\s*/\s*(?=[\w(~])|\bmod\b|(?<=[\w)\]])\s*%\s*(?=[\w(])"),
    "PX26": gate.RAW_MEMORY,
    "PX27": rx(r"\blam\b|\bllam\b|\bfix\b|\bcloref\w*|\bcloptr\w*|\bclo\w*\b(?=\s*[)>])"),
    "PX28": rx(r"(?m)^var\s+\w+|\bref_make\w*\s*\(|\bref<|\b\w+\s*:\s*ref\("),
    "PX29": rx(r"[\[{]\s*\w+(?:\s*,\s*\w+)*\s*:\s*int\b"),
    "PX30": rx(r"\bextern\s+(?:fun|fn|fnx|prfun|castfn|praxi)\b"),
    "PX35": rx(r"\$showtype\b|\bprval\s+[^=\n]*=\s*\$UN\b"),
    "PX36": rx(r"\b(?:__free|ptr_free|free@|\w+_free_unsafe|mfree\w*)\b"),
    "PX37": rx(r"\b(?:ptr0?|Ptr0?|Ptr1|cPtr[01]|the_null_ptr|ptr_null|ptr_is_null|ptr_isnot_null|addr@|view@)\b"),
    "PX38": rx(r"\belse\s+(?:0|~1|false|\(\))\s*(?=$|\n|end\b|\)|\||,)"),
    "PX40": rx(r"#pragma\b|\bATS_DYNLOADFLAG\b|\$tempenver\b|#define\s+ATS_\w+"),
}
P41 = rx(r"\bSKIP\b|\bDISABLED\b|\bWILL_FAIL\b|\bSKIP_RETURN_CODE\b|\bSKIP_REGULAR_EXPRESSION\b"
         r"|\bunittest\.skip\w*|\bself\.skipTest\b|\bpytest\.mark\.skip\w*|\bexpectedFailure\b")
P43 = rx(r"\b(?:TODO|FIXME|XXX|HACK|KLUDGE|WORKAROUND)\b|\b(?:geçici|gecici|şimdilik|simdilik|sonra düzelt)\b", )
SATS_INT_FIELD = re.compile(r"\b\w+\s*=\s*(?:int|uint|size_t|lint)\b(?!\s*\()")
P31 = rx(r"\btest_miss\s*\(\s*true\s*\)|\b(?:errors|err|acc|total)\s*:=\s*0\b"
         r"|\bimplement\s+\w+\s*\([^()]*\)\s*=\s*0\s*$|\bimplement\s+\w+\s*\(\s*\)\s*=\s*0\b")
SATS_INT_RETURN = re.compile(r"(?m)^[ \t]*(?:fun|fn|castfn)\b[^=;]*?\)\s*:\s*(int|ScreenX|ScreenY|PixelDelta|"
                             r"FontUnitDelta|ByteOffset|StoredWord|Int|uint|size_t|lint|llint)\s*(?:=|$)")
SATS_INT_PARAM = re.compile(r"\b\w+\s*:\s*(?:int|uint|size_t|Int|lint)\b(?!\s*\()")
NAMED_KIND = re.compile(r"(?m)^[ \t]*typedef\s+(\w+)\s*=\s*(?:int|uint|size_t|lint)\s*$")
C_FILE_RISK = re.compile(r"\b(?:for|while|do|goto)\b|\b(?:malloc|calloc|realloc|free|alloca|memcpy|memmove|"
                         r"memset|strcpy|strncpy|strcat|sprintf|vsprintf|gets|strlen|atoi|setjmp|longjmp)\s*\("
                         r"|\(\s*(?:const\s+)?(?:unsigned\s+|signed\s+)?(?:char|short|int|long|void|uint\w*|int\w*_t|"
                         r"size_t|float|double|[A-Z]\w*)\s*\*?\s*\)\s*[\w(&*]|\w\s*\+\+|\+\s*=|\[\s*\w+\s*[+-]")


# PX45: records of at least six words that hot code passes around (todo §4.2).
LARGE_RECORDS = ("GlyphRunMeta", "GlyphCore", "GlyphView", "GlyphPosition", "VisualKey", "OtShapeContext",
                 "OtLayoutInfo", "OtCoverageBoundOf", "OtCoverageBound", "OtClassDefBoundOf", "GposMarkInfoOf",
                 "GposSingleInfoOf", "OtContextInfoOf", "GdefClassMetadata")
HOT_PREFIXES = ("src/data_font/glyph/", "src/data_font/opentype/", "src/ui_workspace/visual/")
PX45 = re.compile(r"\b(\w+)\s*:\s*(" + "|".join(LARGE_RECORDS) + r")\b")

RAW_FACES = ("os/fs.sats", "os/fs_buf.sats", "os/file_stamp.sats", "os/vault_path.sats",
             "core_platform/x11.sats", "core_platform/x11_events.sats")
try:
    INGRESS_TABLE = tomllib.loads((ROOT / "tools/lint/ingress.toml").read_text()).get("raw_face_importers", {})
except FileNotFoundError:
    INGRESS_TABLE = {}


def justified(src: gate.Source, offset: int, marker: str = "(*") -> bool:
    line, _ = src.position(offset)
    lines = src.raw.split("\n")
    here = lines[line - 1]
    above = lines[line - 2] if line >= 2 else ""
    return marker in here or marker in above


# Kapının ATS002 için kullandığı ispat gerçeklemesi kalıbı (primplement / primplmnt).
PRIMPLEMENT = re.compile(r"\bprimplm?n?t?(?:ement)?\s+(?:\{[^}]*\}\s*)*(\w+)")


def is_test(path: str) -> bool:
    return path.startswith(("tests/", "tools/"))


# --------------------------------------------------------------------------
# Kurallar
# --------------------------------------------------------------------------

def scan_rules(src: gate.Source, cfg: gate.Config, add, proof_impls: frozenset = frozenset()) -> None:
    path, code = src.path, src.code
    boundary = cfg.is_boundary(path)
    airlock = cfg.is_airlock(path)
    test = is_test(path)
    base = ("test",) if test else ()

    def each(key: str, rule: str, fmt: str, extra=lambda m: ()):
        for m in P[key].finditer(code):
            add(src, m.start(), rule, fmt.format(m=m.group(0).strip()[:60]), base + tuple(extra(m)))

    each("PX01", "PX01", "{m}: tip sistemi atlanıyor")
    for offset, text in src.strings:
        if re.search(r"unsafe\.(sats|dats|hats)$", text):
            add(src, offset, "PX01", f'staload "{text}"', base)
    each("PX02", "PX02", "{m}: denetimsiz dönüşüm ya da aksiyom")
    for m in re.finditer(r"\b(?:extern\s+)?(prfun|prfn|praxi)\s+([A-Za-z_]\w*)", code):
        end = code.find("\n", m.end())
        rest = code[m.end():end if end >= 0 else len(code)]
        # Kapı (ATS002) gibi: ispatı başka bir birimde (.sats'taki prfun için eşleşen .dats'ta)
        # primplement ile verilen prfun aksiyom değildir.
        if not re.search(r"(?<![<>=!:])=(?![<>=])", rest) and m.group(2) not in proof_impls:
            add(src, m.start(), "PX02", f"{m.group(1)} {m.group(2)}: gövdesiz ispat (ispat başka yerde "
                                        f"primplement ile verilmiyorsa aksiyomdur)", base)
    for m in P["PX03"].finditer(code):
        name = m.group(0).split()[1]
        owner = cfg.assume.get(name)
        tag = ("izinli",) if owner == path else ("onaysız",)
        add(src, m.start(), "PX03", f"{m.group(0)}: soyut tipin değişmezleri burada elle korunuyor", base + tag)
    each("PX04", "PX04", "{m}: indeks kanıtsız kazanılıyor ya da atılıyor",
         lambda m: ("airlock",) if airlock else ())
    each("PX05", "PX05", "{m}: işaret/genişlik dönüşümü")
    each("PX06", "PX06", "{m}: kapsamsız eşleşme")
    for start, _ in src.c_blocks:
        add(src, start, "PX08", "satır içi C bloğu", base + (("sınır",) if boundary else ()))
    for offset, text in src.strings:
        if gate.BINDING.match(text):
            add(src, offset, "PX09", f'"{text}": C bağlaması', base + (("sınır",) if boundary else ()))
    each("PX09v", "PX09", "{m}: C değeri/tipi içe alınıyor", lambda m: ("sınır",) if boundary else ())
    each("PX10", "PX10", "{m}: tipli kontrol akışından kaçış")
    each("PX13", "PX13", "{m}: değişmez çalışma zamanında denetleniyor, tutmazsa durur/atılır",
         lambda m: ("airlock",) if airlock else ())
    for m in P["PX14"].finditer(code):
        tags = base + (("gerekçeli",) if justified(src, m.start(), "(* clamp:") else ())
        add(src, m.start(), "PX14", f"{m.group(0).strip()[:60]}: aralık dışı değer sessizce düzeltiliyor", tags)
    each("PX15", "PX15", "{m}: indeks çalışma zamanında sınanıyor")
    each("PX16", "PX16", "{m}: dinamik ofsetle Buf erişimi")
    for m in P["PX17"].finditer(code):
        tags = base + (("gerekçeli",) if justified(src, m.start()) else ())
        add(src, m.start(), "PX17", f"{m.group(0).strip()[:40]}: sonuç kullanılmadan atılıyor", tags)
    for m in P["PX18"].finditer(code):
        add(src, m.start(), "PX18", f"{re.sub(r'\s+', ' ', m.group(0).strip())[:70]}: hata sabit değere eşleniyor", base)
    each("PX20", "PX20", "~1: sayıyla kodlanmış 'yok' durumu")
    each("PX22", "PX22", "{m}: indeks kaybeden düz aritmetik")
    each("PX23", "PX23", "{m}: taşma ispatlanmıyor")
    each("PX24", "PX24", "{m}: bölen sıfırdan farklı ispatlanmıyor")
    each("PX26", "PX26", "{m}: ham C bellek erişimi",
         lambda m: ("izinli",) if boundary or cfg.matches(path, cfg.raw_memory_files) else ())
    each("PX27", "PX27", "{m}: öbekte ayrılan kapanış")
    each("PX28", "PX28", "{m}: değişebilir global durum")
    each("PX29", "PX29", "{m}: negatif olabilen indeks niceleyicisi")
    if path.endswith((".dats", ".hats", ".dats.in")):
        each("PX30", "PX30", "{m}: yüz (.sats) dışında bildirim")
    each("PX35", "PX35", "{m}: hata ayıklama kalıntısı ya da kabul edilen ispat adımı")
    each("PX36", "PX36", "{m}: doğrusal kaynak elle tüketiliyor")
    each("PX37", "PX37", "{m}: ham işaretçi")
    each("PX38", "PX38", "{m}: başarısız dal sabit değer üretiyor")
    each("PX40", "PX40", "{m}: derleyici davranışını değiştiren işaret")
    for m in P43.finditer(src.raw):
        add(src, m.start(), "PX43", f"{m.group(0)}: tamamlanmamış olarak işaretli", base)
    if test:
        for m in P41.finditer(src.raw):
            add(src, m.start(), "PX41", f"{m.group(0)}: test atlanabilir/ters çevrilebilir", base)
        for m in P31.finditer(code):
            add(src, m.start(), "PX31", f"{m.group(0).strip()[:50]}: test denetimi sabitleniyor", base)
    # PX45: sıcak modülde büyük kayıt değerle (& ya da ! yok)
    if path.startswith(HOT_PREFIXES):
        for m in PX45.finditer(code):
            add(src, m.start(), "PX45", f"{m.group(1)}: {m.group(2)} değerle geçiyor", base)
    # Ingress duvarı: ham dış dünya yüzleri yalnızca ingress ve sahiplerinden içe alınır
    if path.startswith("src/") and not path.startswith(("src/ingress/", "src/os/", "src/core_platform/")):
        for offset, text in src.strings:
            face = next((f for f in RAW_FACES if text.endswith(f)), None)
            if face:
                tag = ("taşınacak",) if face in INGRESS_TABLE.get(path, []) else ()
                add(src, offset, "PX44", f'staload "{text}": Ingress dışında dış dünya yüzü', base + tag)
    # Datatype yükü (izin listesinde olsa bile)
    for m in re.finditer(r"(?m)^[ \t]*datatype\s+([A-Za-z_]\w*)", code):
        stop = re.compile(r"(?m)^[ \t]*(?:datatype|datavtype|dataviewtype|fun|typedef|vtypedef|implement|"
                          r"staload|macdef|extern|abstype|absvtype|absviewtype|#)").search(code, m.end())
        body = code[m.end():stop.start() if stop else len(code)]
        if re.search(r"\bof\s+(?!\(\s*\))", body):
            tag = ("izinli",) if cfg.payload_datatypes.get(m.group(1)) == path else ()
            add(src, m.start(), "PX25", f"datatype {m.group(1)}: yüklü kurucular doğrusal değil", base + tag)
    # Açık yüz
    if path.endswith(".sats"):
        for m in SATS_INT_RETURN.finditer(code):
            kind = m.group(1)
            tags = base + (("adlı-tür",) if kind not in ("int", "uint", "size_t", "lint", "llint", "Int") else ())
            tags += (("C-sınırı",) if re.search(r'=\s*"', src.raw[m.start():m.end() + 40].split("\n")[0]) else ())
            add(src, m.start(), "PX19", f"dönüş tipi {kind}: aralık tipte yok", tags)
        for m in re.finditer(r"@\{[^{}]*\}", code):
            for f in SATS_INT_FIELD.finditer(m.group(0)):
                add(src, m.start() + f.start(), "PX21", f"kayıt alanı {f.group(0)}: aralık tipte yok", base)
        for m in re.finditer(r"(?m)^[ \t]*(?:fun|fn)\b[^=;]*?\)\s*:", code):
            head = code[m.start():m.end()]
            for p in SATS_INT_PARAM.finditer(head):
                add(src, m.start() + p.start(), "PX21", f"{p.group(0)}: ön koşul tipte yok", base)
    for m in NAMED_KIND.finditer(code):
        add(src, m.start(), "PX19", f"typedef {m.group(1)} = int: yalnızca belge, çözücü için düz int",
            base + ("adlı-tür",))


def recursion_rules(src: gate.Source, real: gate.Config, empty: gate.Config, metric_names: set, add) -> None:
    rep = gate.Report({"ATS010", "ATS014"})
    gate._metrics(src, empty, rep, metric_names)
    exempt = {(e["file"], e["name"]) for e in real.nonterminating}
    bounded = {(e["file"], n) for e in real.bounded_recursion for n in e["names"]}
    base = ("test",) if is_test(src.path) else ()
    for v in rep.items:
        name = v.message.split(":")[0]
        offset = src._lines[v.line - 1] + v.col - 1 if src._lines else 0
        if v.rule == "ATS010":
            add(src, offset, "PX11", f"{name}: sonlanma ispatlanmıyor",
                base + (("listede",) if (src.path, name) in exempt else ()))
        else:
            add(src, offset, "PX12", v.message.split(":", 1)[1].strip()[:80] if ":" in v.message else v.message,
                base + (("listede",) if (src.path, name) in bounded else ()))


def wildcard_rules(src: gate.Source, empty: gate.Config, add) -> None:
    rep = gate.Report({"ATS006"})
    gate.rule_wildcards(src, empty, rep)
    base = ("test",) if is_test(src.path) else ()
    src.position(0)
    for v in rep.items:
        add(src, src._lines[v.line - 1] + v.col - 1, "PX07", v.message, base)


def c_rules(path: str, text: str, real: gate.Config, add_at) -> None:
    listed = ("izinli",) if real.matches(path, real.c_files) else ("listesiz",)
    add_at(path, 1, 1, "PX32", "C kaynağı: ispatın dışında", listed)
    code = gate.strip_c(text)
    for k, line in enumerate(code.split("\n"), 1):
        for m in C_FILE_RISK.finditer(line):
            add_at(path, k, m.start() + 1, "PX33", f"{m.group(0).strip()[:40]}", listed)


TOOL_PATHS = ("tools/lint/", ".githooks/", "cmake/", "CMakeLists.txt", "tests/CMakeLists.txt")


def other_rules(path: str, text: str, add_at) -> None:
    """Python araçları, hook'lar ve CMake: test atlama/ters çevirme ve TODO."""
    test = is_test(path) or path.startswith(("cmake/", ".githooks/")) or path.endswith("CMakeLists.txt")
    for k, line in enumerate(text.split("\n"), 1):
        if path == "tools/lint/ats_paranoid.py" or path == "tools/lint/test_ats_paranoid.py":
            break  # kendi kural metinleri kalıpların kendisidir
        if test:
            for m in P41.finditer(line):
                add_at(path, k, m.start() + 1, "PX41", f"{m.group(0)}: test atlanabilir/ters çevrilebilir", ("test",))
        for m in P43.finditer(line):
            add_at(path, k, m.start() + 1, "PX43", f"{m.group(0)}: tamamlanmamış olarak işaretli", ())


def toml_rules(text: str, add_at, lines: set | None) -> None:
    section = ""
    for k, line in enumerate(text.split("\n"), 1):
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        if s.startswith("["):
            section = s.strip("[]")
            if s.startswith("[["):
                add_at("tools/lint/ats_purity.toml", k, 1, "PX34", f"{section}: liste istisnası", ())
            continue
        if lines is not None and k not in lines:
            continue
        add_at("tools/lint/ats_purity.toml", k, 1, "PX34", f"[{section}] {s[:70]}", ())


# --------------------------------------------------------------------------
# Toplama
# --------------------------------------------------------------------------

def gate_alarms(files: dict, real: gate.Config, empty: gate.Config) -> list:
    """Kapının bütün kuralları, istisnasız. Gerçek yapılandırmada da düşüyorsa etiketsiz,
    yalnızca boş yapılandırmada düşüyorsa {izinli}."""
    files = {p: t for p, t in files.items() if p.endswith(gate.ATS_SUFFIXES + gate.C_SUFFIXES)}
    paranoid = gate.check(files, empty, set(gate.RULES))
    def key(v):
        return (v.path, v.line, v.rule, re.sub(r"frozen \d+", "frozen", v.message))
    real_found = {key(v) for v in gate.check(files, real, set(gate.RULES))}
    out = []
    for v in paranoid:
        tag = () if key(v) in real_found else ("izinli",)
        if is_test(v.path):
            tag += ("test",)
        out.append(Alarm(v.path, v.line, v.col, "PX00", f"{v.rule} {v.message}", tag))
    return out


def collect(files: dict, only: set | None) -> list:
    real = real_config()
    empty = empty_config(real)
    alarms: list = []

    def add(src: gate.Source, offset: int, code: str, message: str, tags: tuple = ()) -> None:
        line, col = src.position(offset)
        alarms.append(Alarm(src.path, line, col, code, message, tuple(dict.fromkeys(tags))))

    def add_at(path: str, line: int, col: int, code: str, message: str, tags: tuple = ()) -> None:
        alarms.append(Alarm(path, line, col, code, message, tuple(dict.fromkeys(tags))))

    sources = [gate.lex(p, t) for p, t in sorted(files.items()) if p.endswith(gate.ATS_SUFFIXES)]
    metric_names = gate.collect_metrics(sources)
    proof_impls = frozenset(m.group(1) for s in sources for m in PRIMPLEMENT.finditer(s.code))
    for src in sources:
        if only is not None and src.path not in only:
            continue
        src.position(0)
        scan_rules(src, real, add, proof_impls)
        recursion_rules(src, real, empty, metric_names, add)
        wildcard_rules(src, empty, add)
    for path, text in files.items():
        if path.endswith(gate.C_SUFFIXES) and (only is None or path in only):
            c_rules(path, text, real, add_at)
    for path, text in files.items():
        if path.endswith((".py", ".cmake", ".sh")) or path.endswith("CMakeLists.txt") or path.startswith(".githooks/"):
            if only is None or path in only:
                other_rules(path, text, add_at)
    for a in gate_alarms(files, real, empty):
        if only is None or a.path in only:
            alarms.append(a)
    return sorted(set(alarms), key=lambda a: (a.path, a.line, a.col, a.code, a.message))


# --------------------------------------------------------------------------
# Git
# --------------------------------------------------------------------------

def git(*args: str, check: bool = True) -> str:
    proc = subprocess.run(["git", *args], cwd=ROOT, capture_output=True)
    if check and proc.returncode:
        raise SystemExit(proc.stderr.decode(errors="replace"))
    return proc.stdout.decode(errors="replace")


def staged_changes() -> dict:
    """yol -> commit'e girecek eklenen/değişen satır numaraları (yeni dosyada None = hepsi)."""
    out = git("diff", "--cached", "-U0", "--no-color", "--no-ext-diff", "--diff-filter=ACMR", "-M")
    changes: dict = {}
    path = None
    for line in out.split("\n"):
        if line.startswith("+++ "):
            path = line[6:] if line.startswith("+++ b/") else None
            if path:
                changes.setdefault(path, set())
        elif line.startswith("@@") and path:
            m = re.search(r"\+(\d+)(?:,(\d+))?", line)
            start, count = int(m.group(1)), int(m.group(2) or "1")
            changes[path].update(range(start, start + count))
            if count == 0:  # yalnızca silme: komşu satırı işaretle
                changes[path].add(max(1, start))
    return changes


def wanted(path: str) -> bool:
    if path.startswith("vendor/"):
        return False  # üçüncü taraf kaynak: projenin ispat yüzeyi değil
    return (path.endswith(gate.ATS_SUFFIXES + gate.C_SUFFIXES + (".py", ".cmake", ".sh", ".toml"))
            or path.endswith("CMakeLists.txt") or path.startswith(".githooks/"))


def read_tree(staged: bool) -> dict:
    """İzlenen dosyalar: ATS, C, Python araçları, CMake, hook'lar. staged: index anlık görüntüsü."""
    files: dict = {}
    if not staged:
        for p in git("ls-files", "-z").split("\0"):
            if p and wanted(p) and (ROOT / p).is_file():
                files[p] = (ROOT / p).read_text(errors="replace")
        return files
    blobs = {}
    for e in git("ls-files", "-s", "-z").split("\0"):
        if e:
            meta, path = e.split("\t", 1)
            if wanted(path):
                blobs[path] = meta.split()[1]
    proc = subprocess.run(["git", "cat-file", "--batch"], cwd=ROOT, check=True, capture_output=True,
                          input="".join(f"{sha}\n" for sha in blobs.values()).encode())
    data, pos = proc.stdout, 0
    for path in blobs:
        nl = data.index(b"\n", pos)
        size = int(data[pos:nl].split()[2])
        files[path] = data[nl + 1:nl + 1 + size].decode(errors="replace")
        pos = nl + 1 + size + 1
    return files


def head_files(paths: set) -> dict:
    out = {}
    for p in paths:
        proc = subprocess.run(["git", "show", f"HEAD:{p}"], cwd=ROOT, capture_output=True)
        if proc.returncode == 0:
            out[p] = proc.stdout.decode(errors="replace")
    return out


# --------------------------------------------------------------------------
# Çıktı
# --------------------------------------------------------------------------

def render(alarms: list, files: dict, explain: bool) -> None:
    color = sys.stdout.isatty() and not os.environ.get("NO_COLOR")
    paint = {"KRİTİK": "\033[1;31m", "YÜKSEK": "\033[31m", "ORTA": "\033[33m", "BİLGİ": "\033[36m"}
    reset = "\033[0m" if color else ""
    lines_of: dict = {}
    last = None
    for a in alarms:
        if a.path != last:
            print(f"\n== {a.path}")
            last = a.path
        sev = a.severity
        tag = (" {" + ", ".join(a.tags) + "}") if a.tags else ""
        head = f"{paint[sev] if color else ''}[{sev}]{reset}"
        print(f"{head} {a.code} {a.path}:{a.line}:{a.col} {a.message}{tag}")
        text = files.get(a.path)
        if text is not None:
            if a.path not in lines_of:
                lines_of[a.path] = text.split("\n")
            src_lines = lines_of[a.path]
            if 0 < a.line <= len(src_lines):
                print(f"    | {src_lines[a.line - 1].strip()[:150]}")
    if explain and alarms:
        print("\n== Açıklamalar")
        for code in sorted({a.code for a in alarms}):
            sev, title, text = RULES[code]
            print(f"{code} [{sev}] {title}\n    {text}")


def summary(alarms: list) -> None:
    by_code = collections.Counter(a.code for a in alarms)
    by_sev = collections.Counter(a.severity for a in alarms)
    tagged = collections.Counter(t for a in alarms for t in a.tags)
    print("\n== Özet")
    for code, n in sorted(by_code.items()):
        sev, title, _ = RULES[code]
        print(f"  {code} {sev:<7} {n:>6}  {title}")
    print("  seviye: " + "  ".join(f"{s}={by_sev.get(s, 0)}" for s in SEVERITIES))
    if tagged:
        print("  etiket: " + "  ".join(f"{t}={n}" for t, n in sorted(tagged.items())))
    print(f"  toplam alarm: {len(alarms)}")


def main(argv: list) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    mode = ap.add_mutually_exclusive_group()
    mode.add_argument("--all", action="store_true", help="bütün izlenen ağaç")
    mode.add_argument("--staged", action="store_true", help="commit'e girecek değişen satırlar")
    ap.add_argument("paths", nargs="*", help="yalnızca bu dosyalar (çalışma ağacından)")
    ap.add_argument("--min", choices=SEVERITIES, default="BİLGİ")
    ap.add_argument("--rule", action="append", choices=sorted(RULES))
    ap.add_argument("--summary", action="store_true", help="yalnızca sayım tablosu")
    ap.add_argument("--no-explain", action="store_true", help="sondaki açıklamaları yazma")
    ap.add_argument("--explain", choices=sorted(RULES), help="bir kuralın uzun açıklaması")
    ap.add_argument("--list-rules", action="store_true")
    ap.add_argument("--strict", action="store_true", help="alarm varsa çıkış kodu 1")
    args = ap.parse_args(argv)

    if args.list_rules:
        for code, (sev, title, _) in RULES.items():
            print(f"{code} {sev:<7} {title}")
        return 0
    if args.explain:
        sev, title, text = RULES[args.explain]
        print(f"{args.explain} [{sev}] {title}\n\n{text}")
        return 0

    if args.staged:
        files = read_tree(True)
        changes = staged_changes()
        only = {p for p in changes if p in files}
        alarms = collect(files, only)
        # Değişen satırlardaki alarmlar
        shown = [a for a in alarms if a.line in changes.get(a.path, set())]
        # Dosya bazında sayı artışı: değişen satıra düşmeyen yeni açıkları da yakala
        before_files = head_files(only)
        if before_files:
            tree_before = dict(files)
            tree_before.update(before_files)
            old = collections.Counter((a.path, a.code) for a in collect(tree_before, set(before_files)))
            new = collections.Counter((a.path, a.code) for a in alarms)
            shown_keys = collections.Counter((a.path, a.code) for a in shown)
            for (path, code), n in sorted(new.items()):
                grew = n - old.get((path, code), 0)
                if grew > shown_keys.get((path, code), 0):
                    shown.append(Alarm(path, 1, 1, "PX39",
                                       f"{code} sayısı {old.get((path, code), 0)} -> {n} "
                                       f"(değişen satırlarda görünmeyen {grew - shown_keys.get((path, code), 0)} yeni)",
                                       ()))
        if "tools/lint/ats_purity.toml" in changes:
            toml_text = (ROOT / "tools/lint/ats_purity.toml").read_text()
            toml_rules(toml_text, lambda *a: shown.append(Alarm(*a)), changes["tools/lint/ats_purity.toml"])
        for p in changes:
            if p.startswith(TOOL_PATHS) or p.endswith("CMakeLists.txt"):
                shown.append(Alarm(p, 1, 1, "PX42", f"{len(changes[p])} satır değişiyor: denetimi gevşetmiyor mu?", ()))
            if p.endswith(gate.C_SUFFIXES) and p in files:
                shown.append(Alarm(p, 1, 1, "PX32", "C kaynağı değişiyor: ispatın dışında", ()))
        alarms = sorted(set(shown), key=lambda a: (a.path, a.line, a.col, a.code))
    elif args.paths:
        files = read_tree(False)
        for p in args.paths:
            rel = os.path.relpath(os.path.abspath(p), ROOT)
            if rel not in files and (ROOT / rel).is_file():
                files[rel] = (ROOT / rel).read_text(errors="replace")
        only = set()
        for p in args.paths:
            rel = os.path.relpath(os.path.abspath(p), ROOT)
            if (ROOT / rel).is_dir():
                prefix = "" if rel == "." else rel.rstrip("/") + "/"
                only |= {f for f in files if f.startswith(prefix)}
            else:
                only.add(rel)
        alarms = collect(files, only)
    else:
        files = read_tree(False)
        alarms = collect(files, None)
        toml_rules((ROOT / "tools/lint/ats_purity.toml").read_text(), lambda *a: alarms.append(Alarm(*a)), None)

    limit = SEVERITIES.index(args.min)
    alarms = [a for a in alarms if SEVERITIES.index(a.severity) <= limit]
    if args.rule:
        alarms = [a for a in alarms if a.code in set(args.rule)]
    if not args.summary:
        files_text = dict(files)
        if "tools/lint/ats_purity.toml" not in files_text:
            files_text["tools/lint/ats_purity.toml"] = (ROOT / "tools/lint/ats_purity.toml").read_text()
        render(alarms, files_text, not args.no_explain)
    summary(alarms)
    print(f"event=ats_paranoid alarms={len(alarms)}", file=sys.stderr)
    return 1 if (args.strict and alarms) else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
