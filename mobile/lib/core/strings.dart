/// User-visible texts. Sources: docs/17 (screen texts) and docs/18 (shared
/// texts). Screens add their own sections here.
abstract final class Strings {
  static const appName = 'ServerHelm';

  // Navigation (docs/05).
  static const navHome = 'Genel';
  static const navServers = 'Sunucular';
  static const navAlerts = 'Uyarılar';
  static const navSettings = 'Ayarlar';

  // Screen titles (docs/17).
  static const titleLogin = 'Giriş';
  static const titleRegister = 'Hesap oluştur';
  static const titleForgotPassword = 'Parolanı sıfırla';
  static const titleForgotPasswordSent = 'E-postanı kontrol et';
  static const titleResetPassword = 'Yeni parola belirle';
  static const titleResetPasswordDone = 'Parolan güncellendi';
  static const titleVerifyEmail = 'E-postanı doğrula';
  static const titleVerifyEmailDone = 'E-postan doğrulandı';
  static const titleAddServer = 'Sunucu ekle';
  static const titlePairServer = 'Eşleştir';
  static const titleServer = 'Sunucu detayı';
  static const titleMetrics = 'Metrikler';
  static const titleServices = 'Servisler';
  static const titleService = 'Servis detayı';
  static const titleMembers = 'Üyeler';
  static const titleServicePermissions = 'Servis izinleri';
  static const titleCreateInvite = 'Davet oluştur';
  static const titleReports = 'Raporlar';
  static const titleAudit = 'Denetim kaydı';
  static const titleAcceptInvite = 'Davete katıl';
  static const titleAlert = 'Uyarı detayı';
  static const titleAlertRules = 'Uyarı kuralları';

  // Common actions.
  static const continueAction = 'Devam et';
  static const cancel = 'Vazgeç';
  static const delete = 'Sil';
  static const retry = 'Yeniden dene';

  // Spoken labels of icon buttons.
  static const back = 'Geri';
  static const more = 'Daha fazla';
  static const search = 'Ara';
  static const notifications = 'Bildirimler';
  static const notificationsUnread = 'Bildirimler, okunmamış var';
  static const filter = 'Filtrele';
  static const filterActive = 'Filtrele, filtre etkin';
  static const showPassword = 'Parolayı göster';
  static const hidePassword = 'Parolayı gizle';
  static const closeSheet = 'Kapat';

  // State/Feedback.
  static const loading = 'Yükleniyor…';

  // Errors made by the app itself (docs/18, API hata mesajları).
  static const errorNetwork =
      'Bağlantı kurulamadı. İnternetini kontrol edip tekrar dene.';
  static const errorInternal =
      'Beklenmeyen bir hata oluştu. Biraz sonra yeniden dene.';
  static const errorSignedOut = 'Oturum bulunamadı. Yeniden giriş yap.';
  static const errorNoAccess = 'Bu sunucuya artık erişimin yok.';

  // Sheet with unsaved changes (docs/17, common rules).
  static const discardTitle = 'Değişiklikler silinsin mi?';

  // Card/Server.
  static const cpu = 'CPU';
  static const ram = 'RAM';

  // Row/Service actions (docs/18, Command.action).
  static const actionLog = 'Log';
  static const actionStart = 'Başlat';
  static const actionRestart = 'Yeniden başlat';
  static const actionStop = 'Durdur';

  // Field/Code.
  static const verificationCode = 'Doğrulama kodu';
}
