# 19 - Yasal Metinler

Uygulamada gösterilen gizlilik politikası ve kullanım şartlarının **tek kaynağı**. Uygulama bu metinleri kendi içinde taşır, bağlantı olmadan da açılır. `{destek}` = derlemede verilen destek adresi ([12](12-kurulum-ve-yayin.md#apk-yayını)).

- **Kural:** yeni bir veri toplanır, saklama süresi değişir veya yeni bir dış hizmet eklenirse bu dosya **aynı değişiklikte** güncellenir.
- Metin değişince "Son güncelleme" tarihi de değişir.
- Metinler hukukçu incelemesinden geçmedi; geniş kitleye açmadan önce incelenmesi önerilir.

## Gizlilik politikası
Son güncelleme: 2 Ocak 2027

**Kısaca**
ServerHelm, sunucularını izlemen ve paylaşman için gereken verileri işler. Reklam ve kullanım izleme yoktur; verilerin satılmaz.

**Verilerden kim sorumlu**
ServerHelm'i GitHub'daki Mustafayildiiz hesabının sahibi geliştirir ve işletir. İletişim: {destek}

**Hangi veriler işlenir**
- Hesap: adın, e-posta adresin ve parolanın geri çevrilemeyen özeti. Parolanın kendisi saklanmaz.
- Oturum: oturum anahtarlarının özeti ve bildirim için cihaz anahtarı.
- Sunucuların: verdiğin ad ve açıklama; CPU, RAM, disk, sıcaklık ve ağ değerleri, ping süresi, güç ve pil durumu, yeniden başlatma gereği; paylaştığın servislerin adı, imajı ve durumu.
- İşlemler: verilen komutlar, uyarılar, üyelikler, davetler ve bu işlemlerin denetim kaydı. Denetim kaydında IP adresi de bulunabilir.
- Log satırları: yalnızca yetkili biri istediğinde alınır. Loglarda kişisel bilgi olabilir; log yetkisini buna göre ver.
- Terminal: yazdıkların ve ekranda görünenler ServerHelm sunucusundan geçer ama saklanmaz. Yalnızca kimin ne zaman bağlandığı kaydedilir.
- Teknik günlük: isteklerin zamanı, türü, sonucu ve IP adresi.

**Neden işlenir**
Hesabını açmak, sunucularını göstermek, komutları iletmek, uyarı göndermek ve hizmeti kötüye kullanıma karşı korumak için. Dayanak, hizmeti sana sunmak için gerekli olması ve güvenliği sağlamadaki meşru menfaattir.

**Kimler görür**
- Bir sunucuyu paylaştığında, o sunucunun yetkili üyeleri adını, e-posta adresini ve sunucudaki işlemlerini görebilir.
- Hizmetin çalışması için şu hizmetlerden yararlanılır: Cloudflare (bağlantı), Google Firebase (bildirimler; bildirim metni sunucu adını içerir), bir e-posta gönderim hizmeti (doğrulama ve parola e-postaları), GitHub (uygulamanın indirilmesi ve yeni sürüm denetimi; GitHub IP adresini görür). Bu hizmetler verileri yurt dışında işleyebilir.
- Yasal zorunluluk dışında başka kimseyle paylaşılmaz.

**Ne kadar saklanır**
- Ayrıntılı ölçümler 7 gün, saatlik özetler 1 yıl.
- İstenen log çıktısı 24 saat.
- Bildirimler 90 gün.
- Denetim kaydı 1 yıl, içindeki IP adresi 90 gün.
- Hesabın, sen silene kadar. Komut ve uyarı kayıtları, ait oldukları sunucu silinene kadar.
- Bir sunucu silinince ölçümleri, servisleri, komutları ve uyarıları da silinir; denetim kaydı süresi dolana kadar kalır.
- Veritabanı yedeklerindeki bilgiler, o yedek silinene kadar.
- Teknik günlük için sabit bir süre yoktur.

**Hesabını silersen**
Adın, e-posta adresin, parolanın özeti, oturumların, cihaz anahtarların ve bildirimlerin hemen silinir; denetim kaydındaki IP adreslerin de. Üyesi olduğun sunuculardaki işlemlerin, o sunucuların geçmişi olduğu için adın yerine "Silinmiş kullanıcı" yazılarak kalır. Silme işleminin yapıldığı, adın ve adresin olmadan kaydedilir. Silme geri alınamaz.

**Telefonunda kalanlar**
Oturum anahtarın şifreli olarak, görünüm ayarların ise düz olarak yalnızca telefonunda durur. Kamera yalnızca QR kodu okurken kullanılır, görüntü kaydedilmez veya gönderilmez. Ana ekrana widget eklersen gösterdiği son değerler de telefonunda durur; çıkış yapınca silinir.

**Hakların**
Verilerinin bir kopyasını, düzeltilmesini veya silinmesini isteyebilir, işlenmesine itiraz edebilirsin. Adını Ayarlar'dan kendin değiştirebilir, hesabını oradan silebilirsin. Diğer istekler için {destek} adresine hesabının e-postasından yaz; istek en geç 30 gün içinde sonuçlandırılır. Yanıttan memnun kalmazsan Kişisel Verileri Koruma Kurulu'na başvurabilirsin.

**Değişiklikler**
Bu metin değişirse yeni hâli uygulamanın yeni sürümüyle gelir.

## Kullanım şartları
Son güncelleme: 31 Aralık 2026

**Hizmet**
ServerHelm, sunucularını telefondan izlemeni, servislerini yönetmeni ve başkalarıyla yetki vererek paylaşmanı sağlar. Hesap açarak bu şartları kabul edersin. 18 yaşından küçüksen velinin izni gerekir.

**Hesabın**
Doğru bilgi ver, parolanı kimseyle paylaşma. Hesabında yapılan işlemlerden sen sorumlusun. İzinsiz kullanım fark edersen parolanı değiştir ve bize haber ver.

**Sunucular ve paylaşım**
- Yalnızca sahibi olduğun veya yönetmeye yetkili olduğun sunucuları ekle.
- Kimi davet ettiğin ve hangi yetkiyi verdiğin senin kararındır. Davet kodunu yalnızca güvendiğin kişiye ver.
- Durdurma ve yeniden başlatma, servisi kullananların bağlantısını keser.

**Yasak kullanım**
Başkasının sistemine izinsiz erişmek, hizmeti aksatmak, güvenlik sınırlarını aşmaya çalışmak ve yasa dışı amaçla kullanmak yasaktır.

**Hizmetin sınırları**
ServerHelm ücretsizdir ve olduğu gibi sunulur. Kesintisiz çalışacağı veya her uyarının zamanında ulaşacağı garanti edilmez. Tek izleme aracın olarak güvenme; önemli verilerini ayrıca yedekle. Yasanın izin verdiği ölçüde, kesinti veya veri kaybından doğan zararlardan sorumluluk kabul edilmez.

**Sona erme**
Uygulamayı istediğin zaman bırakabilir, hesabını Ayarlar'dan silebilirsin; önce sahibi olduğun sunucuları silmen gerekir. Bu şartlara aykırı kullanılan hesap kapatılabilir. Hizmet sona erecekse uygulamada önceden duyurulur.

**Uygulanacak hukuk**
Türkiye Cumhuriyeti hukuku uygulanır. Tüketici olarak yasadan doğan hakların saklıdır.
