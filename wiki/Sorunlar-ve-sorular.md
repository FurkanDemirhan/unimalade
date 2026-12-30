# Sorunlar ve sorular

*[English](Problems-and-questions)*

## Kurulum duruyor
| Mesaj | Ne yapmalı? |
|---|---|
| this is not a GT-I8200 | Telefonunuz başka bir model. Devam etmeyin. |
| battery at ... % | Telefonu en az %25 şarj edin. Kapalıyken de şarj olur. |
| Cannot mount /sdcard (no card?) | Kartı bilgisayarda FAT32 olarak biçimlendirin ve zip dosyasını yeniden kopyalayın. |
| files are missing | Resmi `CODE_..._I8200QJVUAOI1_....tar.md5` dosyasını SD karta kopyalayın ve yeniden başlayın. |
| your files are from another firmware version | Aynısını yapın. |
| no room for ... bytes | SD kartta biraz yer açın. |
| ... in the zip is damaged | Zip dosyasını yeniden indirin ve yeniden kopyalayın. |

## Telefon açılmıyor
- **İlk açılış birkaç dakika sürer.** 10 dakika bekleyin.
- **Logoda takılıyor:** recovery'ye girin (Ses açma + Ana ekran + Güç) ve **wipe data (keeps internal storage)** seçin.
- **Hiçbiri işe yaramıyor:** zip dosyasını yeniden kurun veya [Samsung yazılımına dönün](Samsung-yazilimina-donus). İndirme modu açıldığı sürece telefon kurtarılabilir.

## Sayfalar ve mağazalar açılmıyor, "certificate" hatası
Saate bakın. Pil çıkarıldıktan sonra telefon 2014 yılında açılır ve bütün güvenli bağlantılar başarısız olur. SIM kart veya Wi-Fi varsa saat kendiliğinden
düzelir; yoksa kendiniz ayarlayın: Ayarlar, Tarih ve saat.

## Neler çalışıyor?
| Parça | GT-I8200Q'daki durumu |
|---|---|
| Ekran, dokunma, tuşlar, Wi-Fi, hoparlör ve kulaklık sesi, kameralar, video | çalışıyor |
| Bluetooth | açılıyor ve cihazları buluyor |
| Arama, SMS, mobil veri | r179 sürümünden beri çalışıyor (r174 sürümünde aramalarda ses, çoğu ülkede de mobil veri yoktu) |
| MMS, aramada Bluetooth kulaklık | denenmedi |
| SD kart | çalışan sistemde okunuyor |
| GPS | dışarıda denenmedi |
| Titreşim | deneme telefonumuzda çalışmıyor; motor o telefonda bozuk olabilir |
| Google uygulamaları | yok; Google hizmetlerinin bir kısmının yerini microG alır |

## Uygulamam çalışır mı?
375 deneme uygulamasından 325'i testimizde açılıyor. "Açılıyor" demek, her özelliği çalışıyor demek değildir. Android 10 veya daha eskisini isteyen uygulamaların çoğu açılır;
Android 11 veya daha yenisini isteyenler kurulamaz. Açılanlar arasında resmi Mastodon uygulaması, Tusky, F-Droid ve Aurora Store var. Telefonda 1 GB bellek olduğu için büyük uygulamalar yavaştır.
Banka uygulamaları ve kopya korumalı oyunlar genellikle çalışmayı reddeder.

## Güvenli mi?
Samsung'un bu telefon için hiç yapmadığı düzeltmeleri içerir, ama bu bir **deneme sürümüdür**: sistem uygulamaları herkesin bildiği anahtarlarla imzalanmıştır ve
USB hata ayıklama için izin verdiğiniz bilgisayar tam erişim alır. Bankacılık veya iş için kullanmayın ve yalnızca güvendiğiniz bilgisayarlara izin verin.

## Neden hazır bir sistem dosyası indiremiyorum?
İçinde Samsung'un dosyaları olurdu ve onları paylaşamayız. Kurulum programı onları kendi telefonunuzdan alır.

## Bir hata buldum
[Sorun kaydı açın](https://github.com/FurkanDemirhan/unimalade/issues/new/choose) ve "Bug" formunu seçin. Türkçe yazabilirsiniz. **IMEI numaranızı, seri numaranızı veya `efs.img` dosyasını asla paylaşmayın.**
