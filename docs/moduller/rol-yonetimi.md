# Modül: Rol, İzin ve Davet

**Amaç:** Sunucuyu kontrollü paylaşmak.
**Gereksinimler:** FR-40 - FR-47 · **Tablolar:** `roles`, `permissions`, `role_permissions`, `server_members`, `service_permissions`, `invite_links` · **Ekranlar:** 12, 13, 14, 25
Matris ve rol tavanı: [06](../06-kimlik-ve-yetki.md#rol--izin-matrisi).

## Üyeler
- Üye listesini yalnızca `member.manage` izni olanlar görür.
- Rol operatörden başka bir role değişince servis izinleri silinir. Yeniden operatör olunca izinler boş başlar.
- Sahip çıkarılamaz ve rolü değiştirilemez → 409 `owner_protected`.
- Üye çıkınca üyelik, servis izinleri, o sunucuya ait bildirim tercihi ve oluşturduğu etkin davetler geçersiz olur; o sunucuya ait bildirimleri silinir. Kuyruktaki komutları çalışmaya devam eder (verildiği anda yetkiliydi).

## Servis izinleri
- Yalnızca operatör için ayarlanır → aksi 409 `not_operator`.
- Ekran 13 tüm servisleri gösterir ve **tek seferde** kaydeder. Backend yalnızca değişen servisleri `service_permission.updated` olarak denetime yazar (eski ve yeni değerlerle).
- Değişiklik anında geçerlidir: izin her istekte veritabanından okunur, token'a yazılmaz.

## Davet
- Kod: 12 karakter (eşleştirme koduyla aynı alfabe), `XXXX-XXXX-XXXX`. Link: `https://<alan-adı>/davet/{kod}`. İkisi aynı sırdır; yalnızca hash saklanır, oluşturma yanıtı dışında gösterilmez.
- Süre 1, 7 veya 30 gün (varsayılan 7); kullanım 1-50 (varsayılan 1).
- **Kabul:** hesap ve doğrulanmış e-posta gerekir. Sıra: davet kilitlenir → iptal, süre, kullanım denetlenir → zaten üyeyse 409 (kullanım artmaz) → üyelik yazılır, `used_count` artar.
- Operatör olarak katılan kişi **hiçbir servis izni olmadan** başlar; davet edene bunu hatırlatan bir metin gösterilir.

## Testler
Rol × izin matrisinin tamamı (tablo testi) · yönetici yönetici davet edemez ve yöneticiyi düzenleyemez · süresi dolmuş, iptal edilmiş, dolmuş davet · son kullanım için eşzamanlı iki kabul · yöneticinin rolü düşünce davetlerinin iptali · sahip koruması · IDOR (başka sunucunun üyesi, daveti, servisi).
