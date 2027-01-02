/// User-visible texts. Sources: docs/17 (screen texts) and docs/18 (shared
/// texts). Screens add their own sections here.
abstract final class Strings {
  static const appName = 'ServerHelm';

  // Navigation (docs/05).
  static const navHome = 'Genel';
  static const navServers = 'Sunucular';
  static const navAlerts = 'Uyarılar';
  static const navSettings = 'Ayarlar';

  /// Spoken name of a destination in the menu. The selected state is spoken separately.
  static String tab(String name, int position, int count) =>
      '$name, sekme $position/$count';

  // Screen titles (docs/17).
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
  static const titleMemberPermissions = 'Üye yetkileri';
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
  static const save = 'Kaydet';
  static const all = 'Tümü';
  static const copy = 'Kopyala';
  static const share = 'Paylaş';
  static const openSettings = 'Ayarları aç';
  static const signOut = 'Çıkış yap';

  /// Button that opens again after [time] (docs/18, Geri sayım).
  static String withCountdown(String label, String time) => '$label · $time';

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
  static const errorForbidden = 'Bu eylem için yetkin yok.';
  static const errorNoAccess = 'Bu sunucuya artık erişimin yok.';

  // Why the session ended (docs/18, `refresh_invalid` and `account_disabled`).
  static const sessionExpired = 'Oturumun sona erdi. Yeniden giriş yap.';
  static const accountDisabled = 'Bu hesap devre dışı bırakılmış.';
  static const accountDeleted = 'Hesabın silindi.';

  // Fields checked before sending (docs/18, Alan doğrulama).
  static const errorDisplayName = 'Ad 1-80 karakter olmalı.';
  static const errorEmail = 'Geçerli bir e-posta adresi gir.';
  static const errorPasswordShort = 'Parola en az 10 karakter olmalı.';
  static const errorPasswordLong = 'Parola en çok 128 karakter olabilir.';

  // Sheet with unsaved changes (docs/17, common rules).
  static const discardTitle = 'Değişiklikler silinsin mi?';

  // Labels of API values (docs/18, Durum etiketleri).
  static const healthOk = 'Çevrimiçi';
  static const healthWarning = 'Uyarı';
  static const healthOffline = 'Çevrimdışı';
  static const healthPending = 'Eşleşme bekliyor';
  static const severityWarning = 'Uyarı';
  static const severityCritical = 'Hata';
  static const alertResolved = 'Çözüldü';
  static const kindAgentOffline = 'Ajan çevrimdışı';
  static const kindServiceDown = 'Servis durdu';
  static const commandQueued = 'Kuyrukta';

  // State/Feedback of the servers and alerts (docs/17, common rules).
  static const serversFailed = 'Sunucular yüklenemedi';
  static const serverFailed = 'Sunucu yüklenemedi';
  static const alertsFailed = 'Uyarılar yüklenemedi';
  static const noServers = 'Henüz sunucu yok';
  static const noServersText =
      'İlk sunucunu eklemek veya davet koduyla katılmak için + düğmesine '
      'dokun.';
  static const noResults = 'Sonuç yok';
  static const noResultsText = 'Aramayı veya filtreyi değiştir.';

  // Card/Server (docs/17, 3).
  static const cpu = 'CPU';
  static const ram = 'RAM';
  static String lastSeen(String elapsed) => '$elapsed görüldü';
  static const offlineNote =
      'Ajan çevrimdışı. Komutlar 5 dakika kuyrukta bekler.';
  static const pendingNote = 'Eşleştirmeyi tamamlamak için dokun.';
  static const pendingMemberNote = 'Sahibin eşleştirmesi bekleniyor.';

  // Row/Service actions (docs/18, Command.action).
  static const actionLog = 'Log';
  static const actionStart = 'Başlat';
  static const actionRestart = 'Yeniden başlat';
  static const actionStop = 'Durdur';

  // Server fields (docs/17, 5 and 6; docs/18, Alan doğrulama).
  static const serverName = 'Sunucu adı';
  static const serverNameHint = 'Ev Sunucusu';
  static const serverDescription = 'Açıklama';
  static const serverDescriptionHint = 'Salondaki mini PC';
  static const errorServerName = 'Sunucu adı 1-60 karakter olmalı.';
  static const errorServerDescription =
      'Açıklama en çok 200 karakter olabilir.';

  // Field/Code.
  static const verificationCode = 'Doğrulama kodu';

  // Account fields (docs/17, 1, 2, 18, 20 and 22).
  static const email = 'E-posta';
  static const emailHint = 'ornek@mail.com';
  static const password = 'Parola';
  static const passwordHint = 'Parolan';
  static const displayName = 'Ad soyad';
  static const displayNameHint = 'Adın ve soyadın';
  static const newPassword = 'Yeni parola';
  static const confirmPassword = 'Parolayı doğrula';
  static const passwordsDiffer = 'Parolalar eşleşmiyor';

  // Rules below a new password. The first one is also the hint of screen 2.
  static const ruleLength = 'En az 10 karakter';
  static const ruleMatch = 'Parolalar eşleşiyor';

  // 1. Login.
  static const loginText = 'Sunucularını mobilden izle, yetkiyle paylaş.';
  static const forgotPassword = 'Parolamı unuttum';
  static const login = 'Giriş yap';
  static const toRegister = 'Hesabın yok mu? Kayıt ol';

  // 2. Register.
  static const registerTerms =
      "Hesap oluşturarak Kullanım şartları'nı kabul edersin. Verilerinin nasıl işlendiği Gizlilik politikası'nda yazar.";
  static const registerText =
      'Ev ve ekip sunucularını yetki bazlı paylaşmak için hesap aç.';
  static const register = 'Hesap oluştur';
  static const toLogin = 'Zaten hesabın var mı? Giriş yap';

  // 18. Forgot password.
  static const forgotPasswordText =
      'Hesabına bağlı e-posta adresini gir. Sıfırlama bağlantısını bu adrese '
      'göndereceğiz.';
  static const sendLink = 'Bağlantı gönder';
  static const backToLogin = 'Girişe dön';

  // 19. Reset link sent. The text must not say whether the account exists.
  static String forgotPasswordSentText(String email) =>
      'Bu adrese kayıtlı bir hesap varsa sıfırlama bağlantısı gönderdik: '
      '$email. Bağlantı 30 dakika geçerlidir ve yalnızca bir kez '
      'kullanılabilir.';
  static const openEmailApp = 'E-posta uygulamasını aç';
  static const sendAgain = 'Tekrar gönder';
  static const changeEmail = 'E-posta adresini değiştir';

  // 20. New password.
  static const resetPasswordText =
      'Parolan en az 10 karakter olmalı. Başka hesaplarda kullandığın bir '
      'parolayı seçme.';
  static const updatePassword = 'Parolayı güncelle';
  static const titleResetLinkInvalid = 'Bağlantının süresi doldu';
  static const resetLinkInvalidText =
      'Bu sıfırlama bağlantısı artık geçerli değil. Yeni bir bağlantı iste.';
  static const requestNewLink = 'Yeni bağlantı iste';

  // 21. Password changed.
  static const resetPasswordDoneText = 'Yeni parolanla giriş yapabilirsin.';

  // 22. Verify the address.
  static String verifyEmailText(String email) =>
      '$email adresine 6 haneli bir kod gönderdik. Kodu aşağıya gir.';
  static const resendCode = 'Kodu tekrar gönder';
  static const verify = 'Doğrula';
  static const codeExpired = 'Kodun süresi doldu.';
  static const requestNewCode = 'Yeni kod iste';
  static const newCodeSent = 'Yeni kod gönderildi';
  static const signOutTitle = 'Çıkış yapılsın mı?';
  static const signOutText = 'Bu telefona bildirim gelmez.';

  // 23. Address verified.
  static const verifyEmailDoneText =
      'Hesabın hazır. Şimdi ilk sunucunu ekleyebilirsin.';

  // A new version of the app, on 3 and 17.
  static String newVersion(String version) => 'Yeni sürüm: $version';
  static const newVersionText = 'İndirmek için dokun';
  static String newVersionSetting(String version) => 'Yeni sürüm · $version';
  static const downloadFailed = 'İndirme sayfası açılamadı.';

  // 27. The introduction.
  static const introPages = [
    (
      'Sunucuların cebinde',
      'CPU, RAM, disk ve servislerin durumunu telefonundan gör.',
    ),
    (
      'Sorunu ilk sen bil',
      'Bir servis durunca veya sınır aşılınca telefonuna bildirim gelir.',
    ),
    (
      'Yetki vererek paylaş',
      'Arkadaşlarını davet et, kimin neyi yapabileceğini sen seç.',
    ),
  ];
  static const introSkip = 'Atla';
  static const introNext = 'Devam et';
  static const introStart = 'Başla';

  // The sample values there. No server, service or person is meant.
  static const sampleServer = 'Ev Sunucusu';
  static const sampleUptime = '12 gün çalışıyor';
  static const sampleTemperature = '54 °C';
  static const sampleAlerts = [
    ('nextcloud durdu', 'Ev Sunucusu, az önce'),
    ('Disk %88', 'Ev Sunucusu, 4 dk önce'),
  ];
  static const sampleMembers = [
    ('Derya Aksoy', 'Bütün yetkiler', roleOwner),
    ('Kerem Demir', 'Servisleri yönetir', roleOperator),
    ('Selin Kaya', 'Yalnızca durumu görür', roleViewer),
  ];

  // 28. Help.
  static const titleHelp = 'Yardım ve destek';
  static const guide = 'Rehber';

  /// Text between backticks is a command.
  static const helpGuide = [
    (
      'Sunucumu nasıl eklerim?',
      "Önce sunucuna ServerHelm ajanını kur. Sonra Sunucular'da + düğmesine dokun, sunucuya ad ver. Sunucunda `sudo serverhelm-agent pair` komutunu çalıştır ve çıkan QR kodu okut ya da kodu yaz.",
    ),
    (
      'Servislerim neden görünmüyor?',
      'Ajan yalnızca paylaştığın konteynerleri gösterir. Sunucunda `sudo serverhelm-agent list` ile adları gör, `sudo serverhelm-agent add {ad}` ile ekle.',
    ),
    (
      'Birini nasıl davet ederim?',
      'Sunucunun Üyeler ekranında "Üye davet et"e dokun, rolü seç ve bağlantıyı gönder. Yetkilerini sonra tek tek değiştirebilirsin.',
    ),
    (
      'Davet koduyla nasıl katılırım?',
      'Sunucular\'da + düğmesine dokun, "Davet koduyla katıl"ı seç ve kodu gir.',
    ),
    (
      'Bildirim gelmiyor, ne yapmalıyım?',
      "Telefonun ayarlarında ServerHelm bildirimlerine izin ver. Ayarlar'da uyarı bildirimlerinin açık, sessiz saatin kapalı olduğunu denetle.",
    ),
    (
      'Ajan çevrimdışı görünüyor.',
      'Sunucunun açık ve internete bağlı olduğunu denetle. Sunucunda `sudo serverhelm-agent status` komutu bağlantı durumunu gösterir.',
    ),
    (
      'Terminali nasıl açarım?',
      "Sunucunda `sudo serverhelm-agent terminal enable` komutunu çalıştır. Sonra sunucu sayfasında Terminal'e dokun ve ServerHelm parolanı yaz.",
    ),
    (
      'Hesabımı nasıl silerim?',
      'Ayarlar\'da "Hesabı sil"e dokun ve parolanı yaz. Sahibi olduğun sunucuları önce silmen gerekir.',
    ),
  ];

  static const introAgain = 'Tanıtımı yeniden izle';
  static const support = 'Destek';
  static const sendEmail = 'E-posta gönder';
  static const reportBug = 'Hata bildir';
  static const supportNote =
      "GitHub'daki bildirimler herkese açıktır. Parola, kod, adres veya log paylaşma.";
  static const supportSubject = 'ServerHelm destek';
  static String openFailed(String address) => 'Açılamadı. Adres: $address';

  // 29. About.
  static const titleAbout = 'Hakkında';
  static const aboutLine = 'Sunucularını mobilden izle, yetkiyle paylaş.';
  static const aboutText =
      'ServerHelm, ev sunucularını telefondan izlemek ve güvenle paylaşmak için geliştirildi. Yalnızca paylaştığın servisleri, verdiğin yetki kadar yönetir. Komut satırı erişimi, sen sunucunda ayrıca açmadıkça kapalıdır.';
  static String aboutVersion(String version) => 'Sürüm $version';
  static const sourceCode = 'Kaynak kodu';
  static const licenses = 'Açık kaynak lisansları';

  // 30. The legal texts, which are assets.
  static const titlePrivacy = 'Gizlilik politikası';
  static const titleTerms = 'Kullanım şartları';

  // 3. Home.
  static String openAlerts(int count) => '$count açık uyarı';
  static String alertSubtitle(String server, String elapsed) =>
      '$server, $elapsed';
  static String latestAlert(String title, String server) =>
      'Son: $title, $server';
  static const agentOfflineText =
      'Son bilinen durum gösteriliyor. Komutlar 5 dakika kuyrukta bekler.';
  static const lastKnownState = 'Son bilinen durum';
  static const cpuLastDay = 'CPU, son 24 saat';
  static String highest(String value) => 'En yüksek $value';
  static const recentCommands = 'Son işlemler';
  static const recentCommandsFailed = 'İşlemler yüklenemedi';

  // 4. Server list.
  static const searchServers = 'Sunucu ara';
  static const filterPending = 'Bekleyen';
  static const joinWithCode = 'Davet koduyla katıl';

  // 5. Pair a server.
  static const pairCommandText = 'Sunucunda şu komutu çalıştır:';
  static const pairCommand = 'sudo serverhelm-agent pair';
  static const qrHint = 'QR kodu ajanın terminalinde';
  static const openCamera = 'Kamerayı aç';
  static const cameraDenied =
      'Kamera izni yok. Kodu elle gir veya ayarlardan izin ver.';
  static const cameraFailed =
      'Kamera açılamadı. Kodu elle gir veya yeniden dene.';
  static const enterCode = 'Kodu elle gir';
  static const pairingCode = 'Eşleştirme kodu';
  static const pairingCodeHint = 'XXXX-XXXX';
  static const pairingCodeText = 'Kod 10 dakika geçerli ve tek kullanımlıktır.';
  static const pair = 'Eşleştir';
  static const foreignQr = 'Bu bir ServerHelm kodu değil';
  static const paired = 'Eşleştirildi. Ajan bağlanıyor…';

  // 6. Server detail.
  static String agentInfo(String version) => 'ajan $version';
  static const monitoring = 'İzleme';
  static const metricsValue = 'CPU, RAM, Disk';
  static const management = 'Yönetim (yalnızca sahip)';
  static const editServer = 'Sunucuyu düzenle';

  /// Spoken name of the pencil on a server card.
  static String editServerNamed(String server) => '$server: $editServer';
  static const deleteServer = 'Sunucuyu sil';
  static const revokeAgent = 'Ajan anahtarını iptal et';
  static const pairingUnfinished = 'Eşleştirme tamamlanmadı';
  static String queuedCount(int count) => '$count komut kuyrukta bekliyor';
  static const queuedText =
      'Ajan 5 dakika içinde bağlanmazsa komutlar iptal olur.';
  static const queuedCommands = 'Kuyruktaki komutlar';
  static String queuedCommand(String service, String action) =>
      '$service · $action';
  static const offlineText =
      'Metrikler ve servis durumu, ajan bağlanana kadar güncellenmez.';
  static const revokeTitle = 'Ajan anahtarı iptal edilsin mi?';
  static const revokeText =
      'Sunucu izlenemez. Yeniden bağlamak için eşleştirme gerekir.';
  static const revoke = 'İptal et';
  static String deleteServerTitle(String server) => '$server silinsin mi?';
  static const deleteServerText =
      'Metrikler, servisler, üyeler ve uyarılar kalıcı olarak silinir. '
      'Onaylamak için sunucu adını yaz.';
  static const serverDeleted = 'Sunucu silindi';
  static const serverUpdated = 'Sunucu güncellendi';
  static const agentRevoked = 'Ajan anahtarı iptal edildi';

  // 7. Metrics.
  static const disk = 'Disk';
  static const temperature = 'Sıcaklık';
  static const systemSection = 'Sistem';
  static const ping = 'Ping';
  static const power = 'Güç';
  static const download = 'İndirme';
  static const upload = 'Yükleme';
  static const batteryHealth = 'Pil sağlığı';
  static String pluggedIn(String percent) => 'Prizde, $percent';
  static String onBattery(String percent) => 'Pilde, $percent';
  static const onBatteryTitle = 'Sunucu pille çalışıyor';
  static String onBatteryText(String percent) =>
      '$percent kaldı. Fişi veya elektriği kontrol et.';
  static const rebootTitle = 'Yeniden başlatma gerekiyor';
  static const rebootText =
      'Sistem güncellemesi yeniden başlatınca tamamlanır.';
  static const metricsFailed = 'Metrikler yüklenemedi';
  static const noMetrics = 'Henüz metrik yok';
  static const noMetricsText = 'Ajan veri gönderince grafikler burada görünür.';
  static const rangeHour = '1 sa';
  static const rangeDay = '24 sa';
  static const rangeWeek = '7 gün';
  static const spokenHour = 'son 1 saat';
  static const spokenDay = 'son 24 saat';
  static const spokenWeek = 'son 7 gün';
  static String spokenPercent(num value) => 'yüzde ${value.round()}';
  static String spokenDegrees(num value) => '${value.round()} derece';
  static const spokenUnknown = 'bilinmiyor';

  /// What a screen reader says for a gauge: "CPU yüzde 34".
  static String spokenValue(String metric, num? percent) =>
      '$metric ${percent == null ? spokenUnknown : spokenPercent(percent)}';

  /// What a screen reader says for a chart.
  static String chartSummary({
    required String metric,
    required String range,
    required String now,
    required String highest,
  }) => '$metric, $range, şu an $now, en yüksek $highest';

  // Labels of docs/18 for services and commands.
  static const statusRunning = 'Çalışıyor';
  static const statusStopped = 'Durdu';
  static const statusRestarting = 'Yeniden başlıyor';
  static const statusUnhealthy = 'Sağlıksız';
  static const statusMissing = 'Kaldırılmış';
  static const kindContainer = 'Konteyner';
  static const kindGameServer = 'Oyun sunucusu';
  static const commandSent = 'Ajana iletildi';
  static const commandAcked = 'Yürütülüyor';
  static const commandSucceeded = 'Tamamlandı';
  static const commandFailed = 'Başarısız';
  static const commandRejected = 'Ajan reddetti';
  static const commandTimeout = 'Zaman aşımı';

  // 8. Services.
  static const searchServices = 'Servis ara';
  static const servicesFailed = 'Servisler yüklenemedi';
  static const noServices = 'Servis bulunamadı';
  static const noServicesText =
      'Ajan bu sunucuda paylaşılan konteyner bildirmedi. Sunucuda sudo serverhelm-agent add ile ekleyebilirsin.';
  static const otherGroup = 'Diğer';
  static const startAll = 'Tümünü başlat';
  static String groupRunning(int running, int total) =>
      '$running/$total çalışıyor';
  static String groupStarting(int index, int total) =>
      'Başlatılıyor $index/$total';
  static String groupStarted(String group, int done, int total) =>
      '$group: $done/$total servis başlatıldı';
  static const filterStatus = 'Durum';
  static const filterKind = 'Tür';
  static const apply = 'Uygula';
  static const clear = 'Temizle';

  // 9. Service detail.
  static const serviceFailed = 'Servis yüklenemedi';
  static String serviceDetail(String image, String? memory) =>
      memory == null ? image : '$image · $memory RAM';
  static String stopTitle(String service) => '$service durdurulsun mu?';
  static const stopText = 'Bu servisi kullananların bağlantısı kesilir.';
  static String restartTitle(String service) =>
      '$service yeniden başlatılsın mı?';
  static const restartText = 'Servis kısa süre kullanılamaz.';

  /// State of a command that has not ended, below the service.
  static String inProgress(String status) => '$status…';
  static const commandAccepted = 'Komut kuyruğa alındı';
  static const commandOffline =
      'Ajan çevrimdışı. 5 dakika içinde bağlanmazsa komut iptal olur.';
  static String serviceStarted(String service) => '$service başlatıldı';
  static String serviceStopped(String service) => '$service durduruldu';
  static String serviceRestarted(String service) =>
      '$service yeniden başlatıldı';
  static String commandNotDone(String action, String reason) =>
      '$action tamamlanamadı: $reason';
  static const denied = 'Bu eylem için yetkin yok (403)';
  static const deniedTitle = 'İşlem reddedildi (403)';
  static String _deniedText(String what) =>
      '$what iznin yok. Sunucu sahibinden izin iste.';
  static String deniedStart(String service) =>
      _deniedText('$service servisini başlatma');
  static String deniedStop(String service) =>
      _deniedText('$service servisini durdurma');
  static String deniedRestart(String service) =>
      _deniedText('$service servisini yeniden başlatma');
  static String deniedLog(String service) =>
      _deniedText('$service servisinin logunu okuma');
  static const serviceGone = 'Servis kaldırılmış';
  static const serviceGoneText =
      'Konteyner sunucuda bulunamadı. Geri gelirse izinler korunur.';
  static const statusOnly = 'Yalnızca durum görünür';
  static const statusOnlyText =
      'Bu serviste eylem ve log iznin yok. Yetki için sunucu sahibine başvur.';
  static const fetchLog = 'Logu getir';
  static const refreshLog = 'Logu yenile';
  static const fetchingLog = 'Log isteniyor…';
  static String logTitle(int lines) => 'Log (son $lines satır)';
  static const logEmpty = 'Log boş.';
  static const commandHistory = 'Komut geçmişi';
  static const historyFailed = 'Komut geçmişi yüklenemedi';
  static const historyEmpty = 'Henüz komut yok';
  static const historyHidden =
      'Komut geçmişi yalnızca yönetici ve sahibe görünür.';
  static String commandGiven(String user, String action) =>
      '$user, $action komutunu verdi';

  // Labels of the roles (docs/18).
  static const roleOwner = 'Sahip';
  static const roleAdmin = 'Yönetici';
  static const roleOperator = 'Operatör';
  static const roleViewer = 'İzleyici';

  // 12. Members.
  static const membersFailed = 'Üyeler yüklenemedi';
  static const inviteMember = 'Üye davet et';
  static const membersNote =
      'Yetkilerini görmek veya değiştirmek için bir üyeye dokun.';
  static String self(String name) => '$name (sen)';
  static const summaryOwner = 'Tüm yetkiler';
  static const summaryCustomized = 'Özelleştirilmiş';
  static const summaryAdmin = 'Servisler ve üyeler';
  static const summaryOperator = 'Tüm servisler';
  static const summaryViewer = 'Yalnızca görür';
  static const notYourself = 'Kendi yetkilerini değiştiremezsin.';
  static const notTheOwner = 'Sahibin yetkileri değiştirilemez.';
  static const notThisMember = 'Bu üyenin yetkilerini değiştiremezsin.';

  // 13. Permissions of a member.
  static const permissionsFailed = 'Yetkiler yüklenemedi';
  static const preset = 'Ön ayar';
  static const presetAdminText =
      'Her şeyi yönetir; sunucuyu düzenleyemez ve silemez.';
  static const presetOperatorText = 'Servisleri yönetir, uyarıları onaylar.';
  static const presetViewerText = 'Yalnızca görür, işlem yapamaz.';
  static String customizedPreset(String preset) => '$preset, özelleştirilmiş';
  static const backToPreset = 'Ön ayara dön';
  static const adminPresetNote =
      'Yönetici ön ayarını yalnızca sahip verebilir.';
  static const readLogs = 'Log oku';
  static const scopeAll = 'Tümü';
  static const scopeSome = 'Seçtiklerim';
  static const scopeNone = 'Kapalı';
  static String serviceCount(int count) => '$count servis';
  static String mayStart(String name) =>
      '$name hangi servisleri başlatabilsin?';
  static String mayStop(String name) => '$name hangi servisleri durdurabilsin?';
  static String mayRestart(String name) =>
      '$name hangi servisleri yeniden başlatabilsin?';
  static String mayReadLogs(String name) =>
      '$name hangi servislerin logunu okuyabilsin?';
  static const scopeAllNote = 'Sonradan eklenen servisler de buna dahildir.';
  static const scopeAllLocked =
      '“Tümü”nü yalnızca bütün servislerde yetkisi olan verebilir.';
  static const noServicesToChoose =
      'Ajan bağlanıp servisleri bildirince seçebilirsin.';
  static const done = 'Tamam';
  static const acknowledgeAlerts = 'Onayla ve çöz';
  static const acknowledgeAlertsText = 'Açık uyarıları kapatabilir';
  static const manageRules = 'Kuralları düzenle';
  static const manageRulesText = 'Hangi durumda uyarı çıkacağını seçer';
  static const records = 'Kayıtlar';
  static const allCommands = 'Tüm komut geçmişi';
  static const allCommandsText = 'Kapalıyken yalnızca kendi komutlarını görür';
  static const reportsText = 'Çalışma süresi ve kullanım özetleri';
  static const auditText = 'Kimin ne yaptığını görür';
  static const manageMembers = 'Üyeleri yönet';
  static const manageMembersText = 'Davet eder, çıkarır ve yetki verir';
  static const terminalPermissionText = 'Sunucuda her komutu çalıştırabilir';
  static String giveTerminalTitle(String name) =>
      '$name için terminal açılsın mı?';
  static const giveTerminalText =
      'Sunucuda her komutu çalıştırabilir ve Linux parolanı ele geçirip tam '
      'yönetici olabilir. Yalnızca tam güvendiğin kişiye aç. Yetkiyi sonra '
      'kapatman, o sırada açtığı erişimi geri almaz.';
  static const giveTerminal = 'Aç';
  static const notYours = 'Bu yetki sende yok';
  static const onlyOwnerGives = 'Yalnızca sahip verebilir';
  static const permissionsNote =
      'Her üye sunucuyu, servisleri ve uyarıları görür. Sunucuyu düzenleme, '
      'silme ve ajan eşleştirme yalnızca sahiptedir.';
  static String changes(int count) => '$count değişiklik';
  static const permissionsSaved = 'Yetkiler kaydedildi';
  static const leaveTitle = 'Kaydetmeden çıkılsın mı?';
  static String leaveText(String name, int count) =>
      '$name için yaptığın $count değişiklik silinir.';
  static const leaveWithoutSaving = 'Kaydetmeden çık';
  static const stay = 'Kal';
  static const removeMember = 'Üyeyi çıkar';
  static String removeMemberTitle(String name) => '$name çıkarılsın mı?';
  static const removeMemberText =
      'Üye bu sunucuya artık erişemez. Oluşturduğu davetler iptal edilir.';
  static const remove = 'Çıkar';
  static const memberRemoved = 'Üye çıkarıldı';

  // 14. Create an invite.
  static const invitesFailed = 'Davetler yüklenemedi';
  static const role = 'Rol';
  static const roleNote = 'Sahip rolü davetle verilemez.';
  static const roleNoteAdmin = 'Yönetici rolünü yalnızca sahip verebilir.';
  static const validity = 'Geçerlilik süresi';
  static String days(int count) => '$count gün';
  static const maxUses = 'Kullanım sayısı';
  static const errorMaxUses = 'Kullanım sayısı 1-50 arasında olmalı.';
  static const createInvite = 'Davet bağlantısı oluştur';
  static const inviteLink = 'Davet bağlantısı';
  static String inviteCodeLine(String code) => 'Kod: $code';
  static String inviteSummary(int days, int maxUses, String role) =>
      '$days gün geçerli · en fazla $maxUses kullanım · rol: $role';
  static const inviteOnce = 'Bu bağlantı bir daha gösterilmez.';
  static const inviteOperatorNote =
      'Operatör katılınca bütün servisleri yönetebilir. Yetkilerini Üyeler '
      'ekranından değiştirebilirsin.';

  /// What "Paylaş" sends (docs/18, Davet paylaşım metni).
  static String inviteMessage(String server, String url, String code) =>
      "$server sunucusuna davet edildin. ServerHelm'de aç: $url\n"
      'Açılmazsa uygulamada bu kodu gir: $code';
  static const activeInvites = 'Etkin davetler';
  static String inviteUses(String role, int used, int max) =>
      '$role · $used/$max kullanım';
  static String inviteDetail(String creator, String validUntil) =>
      '$creator · $validUntil';
  static String validUntil(String date) => '$date tarihine kadar';
  static const revokeInvite = 'Daveti iptal et';
  static const revokeInviteTitle = 'Davet iptal edilsin mi?';
  static const revokeInviteText = 'Bağlantı ve kod artık çalışmaz.';
  static const inviteRevoked = 'Davet iptal edildi';

  // 25. Accept an invite.
  static const acceptInviteText = 'Sana gönderilen kodu gir.';
  static const inviteCode = 'Davet kodu';
  static const inviteCodeHint = 'XXXX-XXXX-XXXX';
  static const inviteServer = 'Sunucu';
  static const inviteRole = 'Rolün';
  static const invitedBy = 'Davet eden';
  static const inviteValidity = 'Geçerlilik';
  static const roleAdminText = 'Servisleri yönetir, üye ve uyarı kuralı ekler.';
  static const roleOperatorText = 'Servisleri yönetir, uyarıları onaylar.';
  static const roleViewerText = 'Yalnızca durumu ve metrikleri görür.';
  static const join = 'Katıl';
  static String joined(String server) => '$server sunucusuna katıldın';
  static const alreadyMember = 'Bu sunucunun zaten üyesisin.';
  static const goToServers = 'Sunuculara git';

  // 15. Reports.
  static const reportFailed = 'Rapor yüklenemedi';
  static const availability = 'Çalışma süresi';
  static String lastDays(int count) => 'Son $count gün';
  static const noReportData = 'Henüz veri yok';
  static const commandCount = 'Komut sayısı';
  static String deniedCount(int count) => '$count reddedildi';
  static const openedAlerts = 'Açılan uyarı';
  static String resolvedCount(int count) => '$count çözüldü';
  static const offlineTime = 'Çevrimdışı';
  static const totalTime = 'Toplam süre';
  static const dailyCommands = 'Günlük komut sayısı';

  /// What a screen reader says for the chart.
  static String dailyCommandsSummary({
    required int days,
    required int total,
    required int highest,
  }) => '$dailyCommands, son $days gün, toplam $total, en yoğun günde $highest';

  // 31. Terminal.
  static const titleTerminal = 'Terminal';
  static const fullAccess = 'Tam erişim';
  static const notConnected = 'Bağlı değil';
  static const terminalOff = 'Kapalı';
  static const terminalFailed = 'Terminal açılamadı';
  static const openTerminal = 'Terminali aç';
  static String openTerminalText(String server) =>
      '$server üzerinde tam erişim açılır. Devam etmek için ServerHelm '
      'parolanı yaz.';
  static const connect = 'Bağlan';
  static const connectAgain = 'Yeniden bağlan';
  static const paste = 'Yapıştır';
  static const terminalOutput = 'Terminal ekranı';
  static const closeTerminalTitle = 'Terminal kapatılsın mı?';
  static const closeTerminalText = 'Çalışan işlem durur.';
  static const keySlash = 'Eğik çizgi';
  static const keyDash = 'Tire';
  static const keyPipe = 'Dikey çizgi';
  static const keyTilde = 'Dalga işareti';
  static const keyLeft = 'Sol ok';
  static const keyDown = 'Aşağı ok';
  static const keyUp = 'Yukarı ok';
  static const keyRight = 'Sağ ok';
  static const terminalEnded = 'Oturum kapandı.';
  static const terminalIdle = '10 dakika işlem yapılmadığı için kapandı.';
  static const terminalMaxDuration = '4 saatlik süre doldu.';
  static const terminalRevoked = 'Terminal yetkin kaldırıldı.';
  static const terminalUnreachable = 'Sunucuya ulaşılamadı.';
  static const terminalLost = 'Bağlantı koptu.';
  static const terminalReplaced = 'Terminal başka bir yerde açıldı.';
  static const terminalError = 'Terminal açılamadı.';
  static const terminalDisabled = 'Bu sunucuda terminal kapalı';
  static const terminalDisabledText =
      'Terminal, telefondan SSH gibi her komutu çalıştırmanı sağlar.';
  static const terminalRisk = 'Açmadan önce bil';
  static const terminalRiskText =
      'Terminale erişen kişi, seçtiğin Linux kullanıcısının yapabildiği her '
      'şeyi yapabilir.';
  static const enableTerminal = 'Açmak için sunucunda çalıştır';
  static const enableTerminalCommand = 'sudo serverhelm-agent terminal enable';
  static const terminalRefreshes = 'Açınca bu sayfa kendiliğinden yenilenir.';
  static const terminalOffline = 'Terminal bağlı değil';
  static const terminalOfflineText =
      'Sunucudaki terminal programına ulaşılamıyor. Sunucunun açık olduğunu '
      'denetle.';
  static const terminalReconnects =
      'Bağlanınca bu sayfa kendiliğinden yenilenir.';

  // 26. Console.
  static const titleConsole = 'Konsol';
  static const consoleValue = 'Komut ve log';
  static const clearScreen = 'Ekranı temizle';
  static const consoleEmpty =
      'Aşağıdan bir komut seç veya yaz. Yalnızca iznin olan komutlar '
      'önerilir.';
  static const command = 'Komut';
  static const commandHint = 'Komut yaz';
  static const run = 'Çalıştır';
  static const helpStatus = 'sunucu ve servis durumu';
  static const helpLogs = 'son log satırları';
  static const helpRestart = 'servisi yeniden başlat';
  static const helpStart = 'servisi başlat';
  static const helpStop = 'servisi durdur';
  static const helpHelp = 'bu liste';
  static const helpClear = 'ekranı temizle';
  static const noSuchCommand = 'Böyle bir komut yok.';
  static const noMatchingService = 'Uyan servis yok.';
  static const nothingToStart = 'Başlatabileceğin durmuş servis yok.';
  static const nothingToControl = 'Bunu yapabileceğin çalışan servis yok.';
  static String unknownCommand(String text) =>
      '"$text" diye bir komut yok. Komutları görmek için help yaz.';
  static String whichService(String command, String? service) => service == null
      ? 'Hangi servis?'
      : 'Hangi servis? Örnek: $command $service';
  static String unknownService(String name) =>
      '"$name" adlı bir servis yok. Servisleri görmek için status yaz.';
  static String ambiguousService(String name) =>
      '"$name" adında birden çok servis var. Komutu servisin kendi '
      'sayfasından ver.';
  static String alreadyRunning(String service) => '$service zaten çalışıyor.';
  static String stillRestarting(String service) =>
      '$service yeniden başlıyor. Bitmesini bekle.';
  static String alreadyStopped(String service, {required bool canStart}) =>
      '$service zaten durmuş.'
      '${canStart ? ' Başlatmak için: start $service' : ''}';
  static String serverValues(String cpu, String ram, String disk) =>
      'CPU $cpu, RAM $ram, Disk $disk';

  // Told without asking the backend (docs/18, API hata mesajları).
  static const errorCommandInProgress =
      'Bu serviste süren bir komut var. Bitmesini bekle.';
  static const errorServiceMissing = 'Bu servis sunucudan kaldırılmış.';

  // 16. Audit log.
  static const auditFailed = 'Denetim kaydı yüklenemedi';
  static const searchAudit = 'Kullanıcı veya hedef ara';
  static const filterSucceeded = 'Başarılı';
  static const filterDenied = 'Reddedilen';
  static const auditSucceeded = 'Başarılı';
  static const auditDenied = 'Reddedildi (403)';
  static const auditFailedResult = 'Başarısız';
  static const noAudit = 'Kayıt yok';
  static const noAuditText = 'Filtreyi veya tarih aralığını değiştir.';
  static const filterStart = 'Başlangıç';
  static const filterEnd = 'Bitiş';
  static const filterUser = 'Kullanıcı';

  // Sentences of the audit log (docs/18, Denetim cümleleri). Those that follow the name
  // of the user are put together by [auditBy].
  static const system = 'Sistem';
  static String auditBy(String actor, String what) => '$actor, $what';
  static const auditUnknown = 'bir işlem yaptı';
  static String auditServerCreated(String name) => 'sunucuyu ekledi: $name';
  static const auditServerUpdated = 'sunucu bilgilerini güncelledi';
  static String auditServerDeleted(String name) => 'sunucuyu sildi: $name';
  static const auditAgentPaired = 'ajanı eşleştirdi';
  static const auditAgentRevoked = 'ajan anahtarını iptal etti';
  static String auditCommandCreated(String service, String action) =>
      '$service için $action komutunu verdi';
  static String auditStarted(String service) => '$service servisini başlattı';
  static String auditStopped(String service) => '$service servisini durdurdu';
  static String auditRestarted(String service) =>
      '$service servisini yeniden başlattı';
  static String auditReadLog(String service) => '$service logunu okudu';

  /// Without the user.
  static String auditCommandFailed(
    String service,
    String action,
    String status,
  ) => '$service için $action komutu tamamlanamadı: $status';
  static String auditStartDenied(String service) =>
      '$service servisini başlatmayı denedi';
  static String auditStopDenied(String service) =>
      '$service servisini durdurmayı denedi';
  static String auditRestartDenied(String service) =>
      '$service servisini yeniden başlatmayı denedi';
  static String auditLogDenied(String service) =>
      '$service logunu okumayı denedi';

  /// Without the user.
  static String auditJoined(String member, String role) =>
      '$member sunucuya katıldı ($role)';
  static String auditAccountDeleted(String role) =>
      'Bir üye hesabını sildi ($role)';
  static String auditRemoved(String member) => 'üyeyi çıkardı: $member';
  static String auditRoleChanged(String member, String from, String to) =>
      'rol değiştirdi: $member, $from → $to';
  static String auditPermissionsChanged(String member) =>
      'yetkileri değiştirdi: $member';
  static String auditPermissionUpdated(String member, String service) =>
      'servis iznini değiştirdi: $member, $service';
  static String auditInviteCreated(String role) =>
      'davet bağlantısı oluşturdu ($role)';
  static String auditInviteRevoked(String role) => 'daveti iptal etti ($role)';
  static String auditRuleCreated(String kind) => 'uyarı kuralı ekledi: $kind';
  static String auditRuleUpdated(String kind) =>
      'uyarı kuralını değiştirdi: $kind';
  static String auditRuleDeleted(String kind) => 'uyarı kuralını sildi: $kind';
  static String auditAcknowledged(String title) => 'uyarıyı onayladı: $title';
  static String auditResolved(String title) => 'uyarıyı çözdü: $title';
  static const auditTerminalEnabled = 'Terminal sunucuda açıldı';
  static const auditTerminalDisabled = 'Terminal sunucuda kapatıldı';
  static const auditTerminalOpened = 'terminale bağlandı';
  static String auditTerminalClosed(String time) =>
      'terminal oturumunu bitirdi ($time)';
  static String auditTerminalDenied(String reason) =>
      'terminal açmayı denedi: $reason';
  static const auditNoPermission = 'yetkisi yok';
  static const auditWrongPassword = 'parola hatalı';

  // 11. Alerts and notifications.
  static const alerts = 'Uyarılar';
  static String notificationsWith(int unread) =>
      unread == 0 ? notifications : '$notifications ($unread)';
  static const filterOpen = 'Açık';
  static const filterAcknowledged = 'Onaylanan';
  static const filterResolved = 'Çözülen';
  static const noOpenAlerts = 'Açık uyarı yok';
  static const noOpenAlertsText = 'Her şey yolunda.';
  static const noAcknowledgedAlerts = 'Onaylanan uyarı yok';
  static const noResolvedAlerts = 'Çözülen uyarı yok';
  static const acknowledge = 'Onayla';
  static const resolve = 'Çöz';
  static const alertAcknowledged = 'Uyarı onaylandı';
  static const alertResolvedNow = 'Uyarı çözüldü';
  static const notificationsFailed = 'Bildirimler yüklenemedi';
  static const noNotifications = 'Bildirim yok';
  static const noNotificationsText = 'Yeni uyarılar burada listelenir.';
  static const readAll = 'Tümünü okundu yap';

  /// Spoken before an unread notification.
  static const unread = 'Okunmamış';

  // 24. Alert detail.
  static const alertFailed = 'Uyarı yüklenemedi';
  static const alertServer = 'Sunucu';
  static const alertService = 'Servis';
  static const alertKind = 'Tür';
  static const alertValue = 'Eşik / değer';
  static String thresholdAndValue(String threshold, String value) =>
      '$threshold / $value';
  static const alertStart = 'Başlangıç';
  static const alertAcknowledgedBy = 'Onaylayan';
  static const alertResolvedBy = 'Çözen';
  static const bySystem = 'Kendiliğinden';

  /// Two parts of one value: `14:41 · 5 dk önce`.
  static String withDetail(String first, String second) => '$first · $second';

  // 10. Alert rules.
  static const rulesFailed = 'Kurallar yüklenemedi';
  static const noRules = 'Henüz kural yok';
  static const noRulesText = 'Kural eklemek için + düğmesine dokun.';
  static const rulesNote =
      'Kural tetiklenince sunucu üyelerine, bildirim tercihlerine göre haber '
      'gider.';
  static const ruleOn = 'Açık';
  static const ruleOff = 'Kapalı';
  static const allServices = 'tüm servisler';
  static const addRule = 'Kural ekle';
  static const editRule = 'Kuralı düzenle';
  static const deleteRule = 'Kuralı sil';
  static const deleteRuleTitle = 'Kural silinsin mi?';
  static const deleteRuleText = 'Bu kurala bağlı açık uyarılar çözülür.';
  static const ruleServer = 'Sunucu';
  static const ruleKind = 'Tür';
  static const ruleService = 'Servis';
  static const ruleAllServices = 'Tüm servisler';
  static const ruleCondition = 'Koşul';
  static const ruleAbove = 'Üzerinde';
  static const ruleBelow = 'Altında';
  static const ruleSeverity = 'Önem';
  static String ruleThreshold(String unit) => 'Eşik ($unit)';
  static const ruleMinutes = 'Süre (dakika)';
  static const ruleSeconds = 'Süre (saniye)';
  static String errorThreshold(int min, int max) =>
      'Eşik $min-$max arasında olmalı.';
  static const unitMinutes = 'dakika';
  static const unitSeconds = 'saniye';
  static String errorDuration(String min, String max, String unit) =>
      'Süre $min-$max $unit arasında olmalı.';
  static const ruleSaved = 'Kural kaydedildi';
  static const ruleDeleted = 'Kural silindi';

  // 17. Settings, everything but Görünüm.
  static const pushAlerts = 'Uyarı bildirimleri';
  static const quietHours = 'Sessiz saatler';
  static const quietHoursNote =
      "Sessiz saatte bildirim gelmez ama Uyarılar'da görünür.";
  static String timeRange(String start, String end) => '$start-$end';
  static const quietStart = 'Başlangıç';
  static const quietEnd = 'Bitiş';
  static const errorQuietHours = 'Başlangıç ve bitiş saati aynı olamaz.';
  static const preferencesSaved = 'Tercihler kaydedildi';
  static const notificationPreferences = 'Bildirim tercihleri';
  static const preferencesFailed = 'Bildirim tercihleri yüklenemedi';
  static const preferenceScope = 'Kapsam';
  static const preferenceGeneral = 'Genel';
  static const serverPreference = 'Bu sunucu için özel ayar';
  static const alertKinds = 'Uyarı türleri';
  static const notificationsOff = 'Bildirim izni kapalı';
  static const notificationsOffText = 'Uyarı alabilmek için izin ver.';
  static const account = 'Hesap';
  static const editProfile = 'Profili düzenle';
  static const editProfileValue = 'Ad';
  static const nameUpdated = 'Ad güncellendi';
  static const emailFixed = 'E-posta değiştirilemez.';
  static const changePassword = 'Parolayı değiştir';
  static const currentPassword = 'Mevcut parola';
  static const confirmNewPassword = 'Yeni parolayı doğrula';
  static const passwordChanged =
      'Parolan güncellendi. Diğer oturumlar kapatıldı.';
  static const deleteAccount = 'Hesabı sil';
  static const deleteAccountText =
      'Hesabın kalıcı olarak silinir, geri alınamaz.';
  static const deleteAccountEffects = [
    'Adın, e-posta adresin, oturumların ve bildirimlerin silinir.',
    "Paylaşılan sunuculara erişimin biter. Geçmişteki işlemlerin 'Silinmiş kullanıcı' adıyla kalır.",
    'Sahibi olduğun sunucuları önce silmen gerekir.',
  ];
  static const ownedServersTitle = 'Önce sunucularını sil';
  static const ownedServersText =
      'Sahibi olduğun sunucuları sildikten sonra hesabını silebilirsin.';
  static const toServers = 'Sunuculara git';
  static String version(String version) => '$appName $version';
  static const information = 'Bilgi';

  // 17. Settings, Görünüm.
  static const appearance = 'Görünüm';
  static const theme = 'Tema';
  static const themeSystem = 'Sistem';
  static const themeLight = 'Açık';
  static const themeDark = 'Koyu';
  static const accent = 'Ana renk';
  static const accentGraphite = 'Grafit';
  static const accentBlue = 'Mavi';
  static const accentTeal = 'Turkuaz';
  static const accentPurple = 'Mor';
  static const accentLime = 'Limon';
  static const accentPink = 'Pembe';
  static const accentSand = 'Kum';
  static const darkBase = 'Koyu tema zemini';
  static const darkBaseBlack = 'Siyah';
  static const darkBaseGrey = 'Koyu gri';
  static const glassEffect = 'Cam efekti';
  static const glassEffectText =
      'Kapatınca menü düz renk olur, eski telefonlarda daha akıcıdır.';
  static const animations = 'Animasyonlar';
  static const animationsText = 'Kapatınca geçişler anında olur.';

  // 17. Settings, Kişiselleştirme.
  static const customization = 'Kişiselleştirme';
  static const customizationNote =
      'Bu ayarlar yalnızca bu telefonda geçerlidir.';
  static const serverOrderAndIcons = 'Sunucu sırası ve simgeler';
  static const terminalLook = 'Terminal görünümü';

  // 32. Genel ekranı.
  static const titleHomeSettings = 'Genel ekranı';
  static const serverCard = 'Sunucu kartı';
  static const lookGauge = 'Kadran';
  static const lookBar = 'Çubuk';
  static const lookNumber = 'Sayı';
  static const sections = 'Bölümler';
  static const sectionsNote =
      'Sırayı değiştirmek için tutamacı sürükle. Uyarılar ve çevrimdışı bilgisi '
      'gizlenemez.';
  static const pinnedServices = 'Sabit servisler';
  static const automatic = 'Otomatik';
  static const editHome = 'Genel ekranını düzenle';

  // 33. Sabit servisler.
  static const pinned = "Genel'de hep görünenler";
  static String pinnedOf(int count, int most) => '$count/$most';
  static const nothingPinned = 'Servis seçmezsen sırayı uygulama belirler.';
  static const pinnedNote =
      'Sağlıksız bir servis, sabit olmasa da en üstte görünür.';
  static const otherServices = 'Diğer servisler';

  // 34. Sunucu sırası ve simgeler.
  static const titleServerOrder = 'Sunucular';
  static const serverOrderNote =
      'Genel ve Sunucular sekmesi bu sırayı kullanır. Simgeyi değiştirmek için '
      'sunucuya dokun.';
  static const noIcon = 'Simge seçilmedi';
  static String serverLook(String icon, String tint) =>
      '$icon, ${tint.toLowerCase()}';
  static const sortByName = 'Ada göre sırala';
  static const icon = 'Simge';
  static const color = 'Renk';
  static const iconNote =
      'Yalnızca bu telefonda görünür; sunucunun adı ve diğer üyeler etkilenmez.';
  static const removeIcon = 'Simgeyi kaldır';
  static const iconHardDrives = 'Sunucu';
  static const iconLaptop = 'Laptop';
  static const iconDesktopTower = 'Masaüstü';
  static const iconHouse = 'Ev';
  static const iconGameController = 'Oyun kolu';
  static const iconFilmStrip = 'Film';
  static const iconImage = 'Fotoğraf';
  static const iconCloud = 'Bulut';
  static const iconDatabase = 'Veritabanı';
  static const iconGlobe = 'Dünya';
  static const iconCode = 'Kod';
  static const iconRobot = 'Robot';

  // 35. Terminal görünümü.
  static const fontSize = 'Yazı boyutu';
  static const fontSizeText =
      'Terminal bu boyutla açılır. İçindeyken iki parmakla yine büyütebilirsin.';
  static const sizeSmall = 'Küçük';
  static const sizeMedium = 'Orta';
  static const sizeLarge = 'Büyük';
  static const terminalColors = 'Renkler';
  static const terminalColorsApp = 'Uygulamayla aynı';
  static const terminalColorsAppText = 'Açık ve koyu temayı izler';
  static const terminalColorsBlack = 'Hep siyah';
  static const terminalColorsBlackText = 'Açık temada da koyu kalır';
  static const terminalColorsGreen = 'Yeşil ekran';
  static const terminalColorsGreenText = 'Eski monitörler gibi tek renk';
  static const terminalColorsPaper = 'Kâğıt';
  static const terminalColorsPaperText = 'Krem zemin, koyu yazı';

  // Widgets of the home screen (docs/17, Ana ekran widget'ları). The names in the list of
  // widgets are in strings.xml.
  static const widgetNoAccess = 'Erişim yok';
  static const widgetNoAccessText = 'Bu sunucunun üyesi değilsin.';
  static const widgetNoAlerts = 'Açık uyarı yok';
  static const widgetAllServers = 'Bütün sunucular';
  static const widgetStarting = 'Başlatılıyor…';
  static const server = 'Sunucu';
  static const titleServicesWidget = "Servisler widget'ı";
  static const titleServerWidget = "Sunucu widget'ı";
  static const add = 'Ekle';
  static const serverWidgetNote = 'Durum, CPU, RAM ve disk gösterilir.';
  static String chosenOf(int count, int most) => '$count/$most seçili';
  static String mostServices(int most) => 'En çok $most servis seçebilirsin.';
  static const mostServicesReached = 'Başkasını seçmek için önce birini kapat.';
  static const widgetSignIn = 'Giriş yap';
  static const widgetSignInText =
      'Widget eklemek için önce uygulamada giriş yap.';
  static const widgetNoServersText =
      'Widget eklemek için önce uygulamada bir sunucu ekle.';
  static const openApp = 'Uygulamayı aç';
}
