# Modül: Rol, İzin ve Davet

**Amaç:** Sunucuyu kontrollü paylaşmak.
**Gereksinimler:** FR-40 - FR-47 · **Tablolar:** `roles`, `permissions`, `role_permissions`, `server_members`, `member_permissions`, `service_permissions`, `invite_links` · **Ekranlar:** 12, 13, 14, 25
Model, yetki kodları, ön ayarlar ve yetki verme sınırı: [06](../06-kimlik-ve-yetki.md#yetkilendirme-modeli).

## Üyeler
- Üye listesini yalnızca `member.manage` izni olanlar görür.
- Ön ayar değişince üyenin bütün yetkileri yeni ön ayarın içeriği olur; eski özelleştirme saklanmaz.
- Sahip çıkarılamaz ve yetkileri değiştirilemez → 409 `owner_protected`.
- Üye çıkınca üyelik, yetkileri, o sunucuya ait bildirim tercihi ve oluşturduğu etkin davetler geçersiz olur; o sunucuya ait bildirimleri silinir. Kuyruktaki komutları çalışmaya devam eder (verildiği anda yetkiliydi).
- Hesabını silen üye için de aynısı geçerlidir; denetime `member.removed` yerine `member.account_deleted` yazılır. Sahip, sunucusu dururken hesabını silemez.

## Yetki kaydı
- Ekran 13, ön ayarı ve on ayarlanabilir yetkiyi **tek seferde** kaydeder (`PUT …/permissions`). Üye, ön ayar ve yetkiler aynı transaction'da, sunucu kilidi altında değişir.
- Hedefin o anki yetkileri de denetlenir: bu sırada başkası üyeye daha fazla yetki verdiyse kayıt 403 alır.
- "Tüm servisler" sonradan eklenen servisleri kapsar, "seçilen servisler" kapsamaz.
- Değişiklik anında geçerlidir: yetki her istekte veritabanından okunur, token'a yazılmaz.
- Yetkisi azalan üyenin, artık seçemeyeceği ön ayarı taşıyan etkin davetleri iptal edilir ve her biri `invite.revoked` olarak kaydedilir.
- Denetim: ön ayar değiştiyse `member.role_changed`. Kaydedilen yetkiler ön ayarın içeriğinden farklıysa veya ön ayar aynı kalıp yetki değiştiyse `member.permissions_changed`. İkisi birlikte yazılabilir.

## Davet
- Kod: 12 karakter (eşleştirme koduyla aynı alfabe), `XXXX-XXXX-XXXX`. Link: `https://<alan-adı>/davet/{kod}`. İkisi aynı sırdır; yalnızca hash saklanır, oluşturma yanıtı dışında gösterilmez.
- Süre 1, 7 veya 30 gün (varsayılan 7); kullanım 1-50 (varsayılan 1).
- **Kabul:** hesap ve doğrulanmış e-posta gerekir. Sıra: davet kilitlenir → iptal, süre, kullanım denetlenir → zaten üyeyse 409 (kullanım artmaz) → üyelik yazılır, `used_count` artar.
- Davet yalnızca ön ayar taşır; ince ayar kişi katılınca yapılır. Katılan üyeye ön ayarın **o anki** içeriği yazılır.

## Testler
Ön ayar × izin matrisinin tamamı (tablo testi) · her ayarlanabilir kod tek başına · üç servis kapsamı, sonradan eklenen servis dahil · yetki verme sınırı: kendisi, sahip, `member.manage`'lı üye, kendinden fazla yetkili üye, kapsam aşımı ("tüm servisler" ve başka servis), seçilemeyen ön ayar, davet · kayıt sırasında hedefin yetkisi artarsa 403 · süresi dolmuş, iptal edilmiş, dolmuş davet · son kullanım için eşzamanlı iki kabul · yetkisi azalan üyenin davetlerinin iptali · geçiş: eski yetkiler birebir korunur, operatör olmayanın eski servis satırı etkin olmaz · sahip koruması · IDOR (başka sunucunun üyesi, daveti, servisi).
