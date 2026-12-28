# [B-12] Üye bazlı yetkiler

**Paket:** B-12 · **Kulvar:** Backend · **Gereksinimler:** FR-40, FR-41, FR-42, FR-43, FR-44

**Bağımlı olduğu:** [B-11](B-11-service-groups.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/b12-member-permissions`

**GitHub kopyası (isteğe bağlı):** [#91](https://github.com/Mustafayildiiz/ServerHelm/issues/91)

**Birleştirme:** Sözleşme testleri [11](../11-api-sozlesmesi.md)'i backend ve mobille iki yönde karşılaştırır. Bu yüzden yetki belgeleri, B-12 ve M-12 ayrı PR'larda hazırlanır ama **art arda** birleştirilir; M-12, B-12'nin dalından başlayabilir. Backend `main`'den kendiliğinden güncellendiği için yeni APK aynı gün kurulur.

## Amaç
Rolü ön ayara çevirmek ve her yetkiyi üye bazında açılıp kapatılabilir yapmak. Mevcut üyelerin yetkisi değişmez, telefondaki eski uygulama çalışmaya devam eder.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [06 Kimlik ve Yetki](../06-kimlik-ve-yetki.md#yetkilendirme-modeli)
- [04 Veritabanı](../04-veritabani.md#yetki), ayrıca "Yetki geçişi"
- [11 API Sözleşmesi](../11-api-sozlesmesi.md#üye-ve-davet-uçları)
- [Modül: Rol Yönetimi](../moduller/rol-yonetimi.md)
- [Modül: Denetim Kaydı](../moduller/denetim-kaydi.md)
- [18 Metinler](../18-metinler.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Yeni migration: `member_permissions` ve 04'teki dört adımlık geçiş, **o sırayla**. Geri migration yetki artırmaz: "tüm servisler" yalnızca o anki servislere yazılır.
- [ ] `Authorizer` yetkiyi üyeden okur; rol adına bakan tek kural sahipliktir. `backend/queries` içinde `role_permissions`, `role_id` ve `roles` geçen her sorgu gözden geçirilir; yetkiyi rolden okuyan kalmaz.
- [ ] Yetki verme sınırı `Authorizer`'da: `can_edit`, `assignable_roles`, `grantable`, `presets[].assignable` ve kayıt aynı koddan geçer.
- [ ] `GET/PUT …/permissions`, `Member.customized`, `permission_ceiling`.
- [ ] Üyelik oluşturan yerler (davet kabulü, seed) ön ayarın içeriğini kopyalar.
- [ ] Yetkisi azalan üyenin davetleri iptal edilir.
- [ ] Eski uçlar yeni tablolarla çalışır (11, "Eski uçlar").
- [ ] Denetim: `member.permissions_changed`; eski `PUT service-permissions` ucu da bunu yazar, `service_permission.updated` artık yazılmaz.

## Kapsam dışı
- Mobil ekranlar ([M-12](M-12-member-permissions.md)).
- Kendi ön ayarını kaydetme, davette ince ayar.
- Eski uçların kaldırılması.

## Bitti ölçütü
- [ ] Rol modülündeki "Testler" bölümünün tamamı otomatik.
- [ ] Geçiş testi: eski şemada dört rol, izinli operatör, operatör olmayan üyede kalmış servis satırı ve etkin operatör daveti hazırlanır; geçişten önce ve sonra her üyenin her servisteki yetkisi aynıdır, davet iptal edilmiştir.
- [ ] Eski uygulamanın kullandığı istekler (`PATCH {role}`, `GET/PUT service-permissions`) test edildi.
- [ ] Yetki değişikliği üyenin bir sonraki isteğinde geçerli.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`backend/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
