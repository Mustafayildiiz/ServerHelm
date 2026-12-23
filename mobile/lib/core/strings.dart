/// User-visible texts. Sources: docs/17 (screen texts) and docs/18 (shared
/// texts). Screens add their own sections here.
abstract final class Strings {
  static const appName = 'ServerHelm';

  // Navigation (docs/05).
  static const navHome = 'Genel';
  static const navServers = 'Sunucular';
  static const navAlerts = 'Uyarılar';
  static const navSettings = 'Ayarlar';

  // Common actions.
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
