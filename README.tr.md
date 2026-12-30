# Unimalade: ART çalışma ortamı ve Android 5–10 uygulama uyumluluğu olan Android 4.2.2

*[English](README.md) · Bu sayfa İngilizce README'nin çevirisidir. Rakamlar farklıysa İngilizce sayfa günceldir.*

*Unimalade (universal + marmalade, yani "evrensel" + "marmelat") Aralık 2026'ya kadar JB-Reborn adını taşıyordu.*

**AOSP 4.2.2 (Jelly Bean MR1)** üzerine kurulmuş, **Samsung Galaxy S3 Mini Value Edition (GT-I8200 / `goldenve3g`, Marvell PXA988, 1 GB RAM)** için özel bir ROM.
Özgün **Holo** görünümünü (isteğe bağlı olarak Android 10 tarzı bir görünüm de var) ve düşük bellek kullanımını korur, ama **ART 5.1** çalışma ortamını kullanır ve **Android 5–10 için yazılmış uygulamaların (minSdk 17–29) çalışması** için büyük bir uyumluluk katmanı içerir:
Java 8 kütüphanesi (java.time, stream'ler, `java.nio.file` ...), Android 5–10 sistem API'leri, yeni NDK uygulamaları için ara kütüphaneler, güncel sertifikalar ve saat dilimleri ve birçok hata düzeltmesi.

`Build.VERSION.SDK_INT` bilerek **17** olarak kalır.

**Kurmak mı istiyorsunuz?** → **[Kurulum sayfası](wiki/Kurulum.md)**

## Bu proje neden var?
Galaxy S3 Mini VE gibi telefonlar (2013, çift çekirdekli Cortex-A9, 1 GB RAM) hâlâ çalışıyor: ekranı, anteni, pili ve sensörleri sağlam. Onları bitiren şey **yazılım**: üretici Android 4.2.2'de durdu, bugün ise çoğu uygulama Android 5 ve üstünü (birçoğu 8 ve üstünü), daha yeni bir TLS'yi, güncel sertifikaları ve yeni kodu çalıştırabilen bir ortamı istiyor. Böyle cihazlar için yeni sürüm topluluk ROM'ları nadiren çıkıyor; kernel ve grafik desteği yok, güncel bir Android için bellek yetmiyor. Sonuçta telefon çekmecede kalıyor.

Unimalade bunun tersini yapar: **çalıştığı bilinen özgün temeli** (AOSP 4.2.2, üreticinin kernel'i ve grafik sürücüleri, Holo arayüzü) korur ve **bugünün dünyasını ona getirir**.

**Neden önemli?**
* **Daha az elektronik atık.** Atılacak bir cihaza kullanışlı ikinci bir hayat verir. Aynı yöntem başka eski cihazlara da uygulanabilir.
* **Eski telefonlarda yeni açık kaynak uygulamalar.** "Bu uygulama Android 5.0 gerektirir" yazısı yerine F-Droid uygulamaları, mesajlaşma uygulamaları ve tarayıcı.
* **Eski cihazlar için temel güvenlik.** Güncel kök sertifikalar, TLS 1.3, saat dilimleri ve kernel güvenlik düzeltmeleri.
* **Erişilebilirlik ve ekonomi.** Ucuz veya elden düşme cihazlar öğrenciler, okullar ve dar gelirli kullanıcılar için işe yarar kalır. Google hesabı gerekmez.
* **Gizlilik ve bağımsızlık.** Bizim yazdığımız her şey açık kaynaktır ve incelenebilir.
* **Ölçülen uyumluluk.** Her değişiklik; nedeni, maliyeti (bellek, boyut, açılış süresi) ve testi olan küçük bir yamadır. Her şey **telefon olmadan QEMU'da** denenebilir.
* **Koruma ve öğrenme.** Eski bir Android'in ne kadar yenilenebileceğini gösterir, zorlukları belgeler ve mobil tarihin bir parçasını yaşatır.

**Ne değildir?** Güncel bir Android değildir (`SDK_INT` 17 kalır; gerçek GPU, Bluetooth LE veya API 30+ isteyen uygulamaların hepsi çalışmaz) ve deneyseldir.

## Durum (28 Aralık 2026)
* **İkinci görünüm "Ten":** Holo'nun yanında, açık ve koyu Android 10 tasarımı. Holo varsayılan kalır. Değiştirmek için: Settings > Unimalade > Look.

  ![Holo, ardından Ten açık (ana ekran, bildirim paneli, Ayarlar) ve Ten koyu, GT-I8200 üzerinde fotoğraflandı](docs/img/look-ten.jpg)
* **64 bit sürüm (deneysel), 28 Aralık 2026'dan beri gerçek donanımda:** Samsung Galaxy J7 2016 kendi başına açılıyor (kernel 3.18; Linux 7.4 de ana ekrana ulaştı) ve sistemi Mali grafik işlemcisi çiziyor. Bilgisayar sürümü USB bellekten açılıyor. J7'de (kernel 3.18) Wi-Fi, ses, Bluetooth açma/kapama ve Cromite tarayıcısı çalışıyor; kamera ve aramalar eksik. **Aynı telefon Linux 7.4 ile de ana ekrana ulaşıyor ve özgür Panfrost sürücüsüyle çiziyor** (30 Aralık 2026); orada Wi-Fi, USB ve ses henüz yok.
* **Pencereler** (varsayılan olarak kapalı): bölünmüş ekran, serbest pencereler ve büyük ekranlar için görev çubuğu.
* **Güncel bir web motoru** (Cromite 153), 2012'nin WebKit'inin yanında, seçtiğiniz uygulamalar için.
* Telefondaki son denenen sürüm **r174**. r102'den beri: uygulamalar için TLS 1.3, PDF, otomatik doldurma, bildirim kanalları, VP9 / HEVC / Opus, HEIF fotoğraflar, Android 6'daki gibi izinler (isteğe bağlı), Smart Lock (isteğe bağlı), hareketlerle gezinme (isteğe bağlı), kendi recovery'miz ve kurulum programı ve daha fazlası.
* **Uygulama testi:** 375 açık kaynak uygulamadan **322'si sorunsuz açılıyor** (kurulum + açılış + çökme yok + pencere önde; QEMU'da r174).
* **Kendi testimiz:** sistemin üzerinde **10.850 kontrol geçiyor, başarısız olan yok** (r174).
* **Bilinen eksikler:** BLE GATT / HID yok, `android.icu` kısmen var, `java.lang.invoke` yok. **Aramalar bağlanıyor, ama r174 sürümünde ses yok (düzeltmesi sonraki sürümde)**, SMS ve mobil veri denenmedi, titreşim deneme telefonumuzda çalışmıyor.
* **Deneyseldir. Yükleme işlemi telefonunuzu bozabilir. Kendi sorumluluğunuzda yaparsınız.** Önce EFS'yi yedekleyin.

### Android 10'un ne kadarı var? (ölçülmüş)

![API ve davranış takibi](docs/img/api-tracker.svg)

| Ne | Sonuç |
|---|---|
| Gerçek kodu olan Android 10 API öğeleri | 54.270 öğenin **%99,2'si** |
| Hâlâ yer tutucu olanlar | %0,5 |
| Eksik olanlar | %0,4; neredeyse hepsi bu telefonda donanımı olmayan alanlarda |
| Gerçek Android 10 ile karşılaştırılan davranış (14.848 öğe) | **12.140'ı aynı sonucu veriyor**, 376'sı farklı; gerisi İngilizce sayfada açıklanıyor |

### Android 4.3 - 10 özellikleri

![Özellik takibi](docs/img/feature-tracker.svg)

**Android 10'dan yenisi (yeni başladı, ayrı sayılır):** amaç, tam destek değil; masaüstü modu ve Android 11 - 17'nin yararlı özellikleri.

![Android 11 - 17 özellik takibi](docs/img/feature-tracker-11-17.svg)

## Bu depoda ne var?
Bu depo AOSP kaynak kodunu içermez. Değişikliklerimiz yama olarak tutulur.

| Klasör | İçerik |
|---|---|
| `patches/` | her AOSP projesi için yamalarımız |
| `overlay/` | hiçbir AOSP projesine ait olmayan dosyalar |
| `kernel-patches/` | cihazdan bağımsız kernel yamaları ([kernel deposu](https://github.com/FurkanDemirhan/android_kernel_samsung_goldenve3g)) |
| `publish/` | manifest dosyaları, ART ağacının farkı, kurulum programı |
| `scripts/` | derleme ve test araçları |
| `tests/selftest/` | cihazda çalışan testler |
| `corpus/` | uygulama testinin listeleri ve sonuçları |
| `docs/` | tasarım, kararlar, kayıtlar (İngilizce); [docs/HANDOFF.md](docs/HANDOFF.md) ile başlayın |
| `wiki/` | kurulum ve yardım sayfaları, Türkçe ve İngilizce |

AOSP kaynakları, **Samsung'un kapalı kaynak dosyaları** ve uygulama APK'ları burada yoktur.
İlgili depo: [cihaz ağacı](https://github.com/FurkanDemirhan/android_device_samsung_goldenve3g).

## Kurulum
GT-I8200Q için: **[wiki/Kurulum.md](wiki/Kurulum.md)**. **[r174 sürümünü indirin](https://github.com/FurkanDemirhan/unimalade/releases/tag/v2026.12.28-r174)**. Diğer sayfalar: [Sorunlar ve sorular](wiki/Sorunlar-ve-sorular.md), [Samsung yazılımına dönüş](wiki/Samsung-yazilimina-donus.md).

## Kendi cihazınıza uyarlayın
Yalnızca küçük bir katman cihaza özeldir. Adım adım rehber: **[docs/PORTING.md](docs/PORTING.md)** (İngilizce). Bir yapay zekâ aracıyla çalışmak isterseniz: [docs/PORTING-QUICKSTART-PROMPT.md](docs/PORTING-QUICKSTART-PROMPT.md).

## Kendiniz derleyin
1. **[docs/BUILD-ART-IMAGE.md](docs/BUILD-ART-IMAGE.md)** sayfasını okuyun (İngilizce).
2. Gerekenler: Docker, yaklaşık 200 GB disk alanı (büyük/küçük harfe duyarlı dosya sistemi), 32 GB veya daha fazla RAM önerilir.
3. Bütün derlemeler **konteyner içinde** yapılır (`scripts/dsh`).
4. Bu tarif temiz bir bilgisayarda baştan sona henüz denenmedi. Bir adım çalışmazsa lütfen sorun kaydı açın.

## Katkıda bulunma
Telefonunuz olmasa da sorun kayıtlarınızı ve pull request'lerinizi bekliyoruz. Önce **[CONTRIBUTING.md](CONTRIBUTING.md)** sayfasını okuyun (İngilizce). En önemlisi: **IMEI, seri numarası, Samsung dosyaları, anahtar veya parola paylaşmayın.** Türkçe yazabilirsiniz.

## Lisans
* Kodumuz (betikler, testler, araçlar): **Apache-2.0** ([LICENSE](LICENSE)). Belgeler: **CC BY 4.0** ([docs/LICENSE](docs/LICENSE)). Kernel yamaları: **GPL-2.0** ([kernel-patches/LICENSE](kernel-patches/LICENSE)).
* `patches/` ve `overlay/`: AOSP ve başka projelerden türetilmiştir; her dosya kendi lisansını korur, bkz. [NOTICE](NOTICE).
* Android, Google'ın ticari markasıdır. Bu projenin Google veya Samsung ile bağlantısı yoktur. Samsung'un kapalı kaynak dosyaları burada yer almaz.
