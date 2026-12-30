# GT-I8200Q'ya kurulum

*[English](Install)*

> **İndirme:** [r179 sürümü](https://github.com/FurkanDemirhan/unimalade/releases/tag/v2026.12.30-r179), 30 Aralık 2026. Kurulum programı, Samsung yazılımı yüklü gerçek bir GT-I8200Q'da iki kez denendi (r170 ve r174 ile): SD kartla ve SD kartsız.

**Önce okuyun**
- Bunu kendi sorumluluğunuzda yaparsınız. Bir şeyler ters gidebilir ve garantiniz bozulabilir.
- **Bütün uygulamalar ve ayarlar silinir.** Fotoğraflarınızı, kişilerinizi ve mesajlarınızı önce güvenli bir yere kopyalayın.
- Arama, SMS ve mobil veri telefonumuzda Türk Telekom SIM kartıyla çalışıyor. MMS denenmedi. Güvendiğiniz tek telefon olarak kullanmayın.

## Gerekenler
- Samsung'un yazılımı yüklü bir GT-I8200Q. Kontrol edin: Ayarlar, Cihaz hakkında, Model numarası.
- **Odin** 3.09 veya daha yenisi ve Samsung USB sürücüsü olan bir Windows bilgisayar. Linux ve macOS'ta aynı işi **Heimdall** yapar.
- Veri aktarabilen bir USB kablosu. (Bazı kablolar yalnızca şarj eder.)
- **FAT32** biçiminde, 1 GB boş yeri olan bir microSD kart. exFAT çalışmaz. (Kartınız yoksa: zip dosyasını USB ile dahili belleğe kopyalayın ve
  5. adımda "install zip from internal storage" seçin. O zaman 4. adımdaki yedek için adb kurulu bir bilgisayar gerekir.)
- En az %50 dolu pil.

Sürümler sayfasından:

| Dosya | Nedir? |
|---|---|
| `unimalade-recovery-v3.tar` | Recovery: sistemi kuran küçük bir menü |
| `unimalade-installer-r179.zip` | Sistemin kendisi |

Samsung'un sürücülerini **aramanıza gerek yok**. Onları paylaşamayız, bu yüzden kurulum programı onları şu anda telefonunuzda olan yazılımdan alır.
**Bu nedenle kurulumdan önce sistemi silmeyin.**

## 1. Sürümünüz doğru mu?
Ayarlar, Cihaz hakkında, **Yapım numarası**: noktadan sonraki kısma bakın. (Ana bant sürümü farklıdır, bu normaldir.) Kurulum için Samsung'un son sürümü olan **I8200QJVUAOI1** dosyaları gerekir.
- **Bu sürüm var:** 2. adıma geçin.
- **Başka bir sürüm var:** resmi I8200QJVUAOI1 yazılımını bulun, arşivi açın ve adı `CODE_` ile başlayan dosyayı SD karta kopyalayın. Kartta 2 GB
  boş yer bırakın. Kurulum programı dosyaları oradan alır.

Emin değilseniz devam edin. Kurulum programı sistemi değiştirmeden **önce** her dosyayı kontrol eder ve biri eksikse durur.

## 2. Hazırlık
1. `unimalade-installer-r179.zip` dosyasını SD karta kopyalayın. Arşivi açmayın.
2. Kartı telefona takın.

## 3. Recovery'yi yükleme
1. Telefonu kapatın.
2. Bir uyarı çıkana kadar **Ses kısma + Ana ekran + Güç** tuşlarını basılı tutun. Sonra **Ses açma** tuşuna basın. Bu, indirme (download) modudur.
3. Odin'i açın ve telefonu bağlayın. "COM" yazan bir kutu renklenir.
4. **"Auto Reboot" seçeneğini kapatın.** "Re-Partition" seçeneğini asla açmayın.
5. **PDA** (veya **AP**) düğmesine tıklayın, `unimalade-recovery-v3.tar` dosyasını seçin, **Start** düğmesine tıklayın ve **PASS** yazısını bekleyin.

Heimdall ile: tar dosyasını açın ve `heimdall flash --RECOVERY recovery.img --no-reboot` komutunu çalıştırın.

## 4. IMEI yedeği alma
1. Pili çıkarın, birkaç saniye bekleyin ve geri takın.
2. "Unimalade recovery v3" görünene kadar **Ses açma + Ana ekran + Güç** tuşlarını basılı tutun.
3. Ses tuşlarıyla gezinin, Ana ekran veya Güç tuşuyla seçin. Menü İngilizcedir.
4. **backup kernel, recovery, EFS to SD card** seçin. "Backup in ..." yazısını bekleyin.
   Kart yoksa bilgisayarda: `adb shell jbr-backup /tmp/backup`, sonra `adb pull /tmp/backup`.

Karttaki `jbr-backup` klasörünü daha sonra bilgisayarınıza kopyalayın. `efs.img` dosyasında IMEI numaranız bulunur: o olmadan, bozulan bir telefon bir daha hiç arama yapamayabilir.
**Bu dosyayı gizli tutun ve kimseye göndermeyin**, bize de.

## 5. Unimalade'i kurma
1. **install zip from SD card** seçin, sonra zip dosyasını seçin.
2. Zip dosyasının imzalı olmadığını söyler. Dosyayı bizim sürümler sayfamızdan indirdiyseniz **Yes** seçin.
3. Bekleyin. Yaklaşık 5 dakika sürer. Pili çıkarmayın.
4. Sonunda **"Done. Unimalade is installed."** yazar.
5. **wipe data (keeps internal storage)** seçin. Bu yapılmazsa telefon açılmayabilir.
6. **reboot system now** seçin. İlk açılış birkaç dakika sürer.

**"Nothing on the phone was changed" yazıp duruyor mu?** Telefonda hiçbir şey değişmedi. Üstündeki satırı okuyun ve [Sorunlar ve sorular](Sorunlar-ve-sorular) sayfasına bakın.

**"DO NOT REBOOT" yazıp duruyor mu?** Telefonu yeniden başlatmayın. Recovery'de kalın ve aynı zip dosyasını bir daha kurun. Kaldığı yerden devam eder.

## 6. İlk açılıştan sonra
- Uygulamalar için F-Droid ve Aurora Store hazırdır. Google hesabı gerekmez.
- Uygulamaların içinde modern web sayfaları: Settings, Web view. Daha çok bellek kullandığı için kapalıdır.

## Eski bir Unimalade'den güncelleme
1. Recovery'de yeni zip dosyasıyla **install zip from SD card** (veya dahili bellekten) seçin. **"wipe data" yapmayın:** uygulamalar ve ayarlar kalır.
2. r174 veya daha eski bir sürümden geliyorsanız: sonra Ayarlar, Diğer, Mobil ağlar, Erişim Noktası Adları sayfasını açın, menü tuşuna basın ve **Varsayılana sıfırla** seçin.
   Bu yapılmazsa mobil veri çalışmaz. Bir önceki sayfada **Veri dolaşımı** ayarına da bakın: eski sürümlerde açıktı.
