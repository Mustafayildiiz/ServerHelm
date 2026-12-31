import 'package:flutter/material.dart';

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../widgets/widgets.dart';

/// Shows every shared component in all of its states. Debug builds only: the
/// route is added behind `kDebugMode`, so its sample texts are not part of
/// `Strings`.
class ComponentGalleryScreen extends StatefulWidget {
  const ComponentGalleryScreen({
    super.key,
    this.initialDark,
    this.initialAccent,
    this.initialGlass,
  });

  static const route = '/debug/components';
  static const title = 'Bileşen galerisi';

  /// Start values of the switches at the top; by default the gallery follows
  /// the settings of the app.
  final bool? initialDark;
  final AppAccent? initialAccent;
  final bool? initialGlass;

  @override
  State<ComponentGalleryScreen> createState() => _ComponentGalleryScreenState();
}

class _ComponentGalleryScreenState extends State<ComponentGalleryScreen> {
  late bool? _dark = widget.initialDark;
  late AppAccent _accent = widget.initialAccent ?? AppAccent.graphite;
  late bool? _glass = widget.initialGlass;
  bool _detailBar = false;
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final dark = _dark ?? Theme.of(context).brightness == Brightness.dark;
    final glass = _glass ?? AppEffects.glassOf(context);
    return Theme(
      data: AppTheme.of(dark ? Brightness.dark : Brightness.light, _accent),
      child: AppEffects(
        glass: glass,
        child: AppShell(
          selectedIndex: _tab,
          onDestinationSelected: (index) => setState(() => _tab = index),
          child: AppPage(
            topBar: _detailBar
                ? GlassTopBar.detail(
                    title: ComponentGalleryScreen.title,
                    onBack: () => Navigator.of(context).maybePop(),
                    onMore: _openMenu,
                  )
                : GlassTopBar.root(
                    title: ComponentGalleryScreen.title,
                    onSearch: () {},
                    onNotifications: () {},
                    hasUnread: true,
                  ),
            action: (label: 'Menüyü aç', onPressed: _openMenu),
            builder: (context, padding) => AppPageColumns(
              padding: padding,
              leading: [
                ListGroup(
                  children: [
                    ThemeRow(
                      selected: dark ? ThemeMode.dark : ThemeMode.light,
                      onChanged: (mode) =>
                          setState(() => _dark = mode == ThemeMode.dark),
                    ),
                    AccentRow(
                      selected: _accent,
                      onChanged: (accent) => setState(() => _accent = accent),
                    ),
                    ToggleRow(
                      label: Strings.glassEffect,
                      description: Strings.glassEffectText,
                      value: glass,
                      onChanged: (value) => setState(() => _glass = value),
                    ),
                    PermissionRow(
                      label: 'Detay üst barı',
                      stateText: _detailBar ? 'Açık' : 'Kapalı',
                      value: _detailBar,
                      onChanged: (value) => setState(() => _detailBar = value),
                    ),
                  ],
                ),
                const _BasicsSection(),
                const _FieldsSection(),
                const _FeedbackSection(),
                const _ConsoleSection(),
              ],
              trailing: const [
                _OverlaysSection(),
                _CardsSection(),
                _RowsSection(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Future<void> _openMenu(BuildContext anchor) async {
    final chosen = await showGlassContextMenu(
      anchor,
      items: const [
        GlassMenuItem(
          value: 'Sunucuyu düzenle',
          icon: AppIcons.pencil,
          label: 'Sunucuyu düzenle',
        ),
        GlassMenuItem(
          value: 'Ajan anahtarını iptal et',
          icon: AppIcons.key,
          label: 'Ajan anahtarını iptal et',
        ),
        GlassMenuItem(
          value: 'Sunucuyu sil',
          icon: AppIcons.trash,
          label: 'Sunucuyu sil',
          danger: true,
        ),
      ],
    );
    if (chosen != null && anchor.mounted) {
      showGlassSnackbar(anchor, chosen, kind: SnackbarKind.info);
    }
  }
}

/// Header and items of one gallery section, spaced like a screen.
class _Section extends StatelessWidget {
  const _Section(this.title, {required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.s16,
    children: [SectionHeader(title), ...children],
  );
}

class _BasicsSection extends StatefulWidget {
  const _BasicsSection();

  @override
  State<_BasicsSection> createState() => _BasicsSectionState();
}

class _BasicsSectionState extends State<_BasicsSection> {
  String _chip = 'Tümü';
  int _days = 30;
  bool _switch = true;

  @override
  Widget build(BuildContext context) {
    return _Section(
      'Temel bileşenler',
      children: [
        const Wrap(
          spacing: AppSpacing.s8,
          runSpacing: AppSpacing.s8,
          children: [
            StatusBadge(kind: StatusKind.success, label: 'Çevrimiçi'),
            StatusBadge(kind: StatusKind.warning, label: 'Uyarı'),
            StatusBadge(kind: StatusKind.error, label: 'Reddedildi (403)'),
            StatusBadge(kind: StatusKind.neutral, label: 'Çevrimdışı'),
            StatusBadge(
              kind: StatusKind.neutral,
              label: 'Eşleşme bekliyor',
              icon: AppIcons.clock,
            ),
            StatusBadge(
              kind: StatusKind.warning,
              label: 'Yeniden başlıyor',
              icon: AppIcons.arrowClockwise,
            ),
          ],
        ),
        AppButton(label: 'Davet bağlantısı oluştur', onPressed: () {}),
        AppButton.secondary(
          label: 'Ajan anahtarını iptal et',
          onPressed: () {},
        ),
        AppButton.quietDanger(
          label: 'Sunucuyu sil',
          icon: AppIcons.trash,
          onPressed: () {},
        ),
        AppButton(
          label: 'Durdur',
          variant: AppButtonVariant.danger,
          onPressed: () {},
        ),
        const AppButton(label: 'Kapalı düğme', onPressed: null),
        AppButton(label: 'Kaydet', busy: true, onPressed: () {}),
        AppLink(label: 'E-posta adresini değiştir', onPressed: () {}),
        AppLink.small(label: 'Parolamı unuttum', onPressed: () {}),
        const AppLink.small(
          label: 'Kodu tekrar gönder · 00:42',
          onPressed: null,
        ),
        Wrap(
          spacing: AppSpacing.s8,
          children: [
            AppIconButton(
              icon: AppIcons.play,
              label: 'Başlat',
              onPressed: () {},
            ),
            AppIconButton(
              icon: AppIcons.stop,
              label: 'Durdur',
              danger: true,
              onPressed: () {},
            ),
            const AppIconButton(
              icon: AppIcons.arrowClockwise,
              label: 'Yeniden başlat',
              onPressed: null,
            ),
          ],
        ),
        FilterChipWrap(
          children: [
            for (final label in const [
              'Tümü',
              'Çevrimiçi',
              'Uyarı',
              'Çevrimdışı',
            ])
              AppFilterChip(
                label: label,
                selected: label == _chip,
                onTap: () => setState(() => _chip = label),
              ),
          ],
        ),
        Segment(
          options: const {7: '7 gün', 30: '30 gün', 90: '90 gün'},
          selected: _days,
          onChanged: (days) => setState(() => _days = days),
        ),
        Wrap(
          spacing: AppSpacing.s16,
          children: [
            AppSwitch(
              value: _switch,
              onChanged: (value) => setState(() => _switch = value),
              semanticLabel: 'Anahtar 1',
            ),
            AppSwitch(
              value: !_switch,
              onChanged: (value) => setState(() => _switch = !value),
              semanticLabel: 'Anahtar 2',
            ),
          ],
        ),
        const Meter(percent: 34),
        const Meter(percent: 85),
        const Meter(percent: 96),
        const Meter(percent: 96, level: MeterLevel.offline),
        const Wrap(
          spacing: AppSpacing.s16,
          runSpacing: AppSpacing.s16,
          children: [
            IconTile.brand(),
            IconTile.message(AppIcons.envelope),
            IconTile.message(AppIcons.checkCircle, status: StatusKind.success),
            IconTile.message(AppIcons.clock, status: StatusKind.warning),
          ],
        ),
      ],
    );
  }
}

class _FieldsSection extends StatefulWidget {
  const _FieldsSection();

  @override
  State<_FieldsSection> createState() => _FieldsSectionState();
}

class _FieldsSectionState extends State<_FieldsSection> {
  final _email = TextEditingController(text: 'ornek@example');
  final _password = TextEditingController(text: 'gizli-parola');
  final _code = TextEditingController(text: '482');
  final _wrongCode = TextEditingController(text: '482915');

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _code.dispose();
    _wrongCode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _Section(
      'Form alanları',
      children: [
        const AppTextField(label: 'Sunucu adı', hint: 'Ev Sunucusu'),
        AppTextField(
          label: 'E-posta',
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          error: 'Geçerli bir e-posta adresi gir.',
        ),
        AppTextField(label: 'Parola', controller: _password, obscure: true),
        const AppTextField(
          label: 'Kapalı alan',
          hint: 'E-posta değiştirilemez.',
          enabled: false,
        ),
        CodeField(controller: _code),
        CodeField(
          controller: _wrongCode,
          error: 'Kod hatalı. Kontrol edip tekrar dene.',
        ),
        const PasswordRules(longEnough: true, matching: false),
        const AppSearchBar(hint: 'Sunucu ara'),
        AppSearchBar(
          hint: 'Kullanıcı veya hedef ara',
          filterActive: true,
          onFilter: () {},
        ),
      ],
    );
  }
}

class _FeedbackSection extends StatelessWidget {
  const _FeedbackSection();

  @override
  Widget build(BuildContext context) {
    return _Section(
      'Durumlar ve bilgi kutuları',
      children: [
        const FeedbackState.loading(),
        FeedbackState.empty(
          icon: AppIcons.hardDrives,
          title: 'Henüz sunucu yok',
          message:
              'İlk sunucunu eklemek veya davet koduyla katılmak için + '
              'düğmesine dokun.',
          actionLabel: 'Sunucu ekle',
          onAction: () {},
        ),
        FeedbackState.error(
          title: 'Sunucular yüklenemedi',
          message: 'Bağlantı kurulamadı. İnternetini kontrol edip tekrar dene.',
          onRetry: () {},
        ),
        const InfoBanner(
          kind: BannerKind.info,
          title: 'Yalnızca durum görünür',
          message:
              'Bu serviste eylem ve log iznin yok. Yetki için sunucu sahibine '
              'başvur.',
        ),
        InfoBanner(
          kind: BannerKind.warning,
          title: 'Bildirim izni kapalı',
          message: 'Uyarı alabilmek için izin ver.',
          action: AppButton.secondary(label: 'Ayarları aç', onPressed: () {}),
        ),
        const InfoBanner(
          kind: BannerKind.error,
          title: 'İşlem reddedildi (403)',
          message:
              'jellyfin servisini durdurma iznin yok. Sunucu sahibinden izin '
              'iste.',
        ),
        const LogBox(
          lines: [
            '[14:31:58] Starting minecraft server 1.21',
            '[14:32:02] Loading world "salon"',
            '[14:32:06] Done (3.8s)! For help, type "help"',
            "[14:41:27] WARN Can't keep up! 2150 ms behind",
            '[14:44:03] ERROR Failed to save chunk',
          ],
        ),
      ],
    );
  }
}

class _ConsoleSection extends StatefulWidget {
  const _ConsoleSection();

  @override
  State<_ConsoleSection> createState() => _ConsoleSectionState();
}

class _ConsoleSectionState extends State<_ConsoleSection> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Section(
    'Konsol',
    children: [
      SizedBox(
        height: 280,
        child: ConsoleOutput(
          onRepeat: (command) => _input.text = command,
          blocks: [
            (
              id: 1,
              command: 'status',
              time: '14:32',
              lines: [
                const ConsoleLine('CPU %34, RAM %61, Disk %72'),
                const ConsoleLine(
                  'Çalışıyor',
                  name: 'minecraft',
                  icon: AppIcons.checkCircle,
                  kind: StatusKind.success,
                ),
              ],
            ),
            (
              id: 2,
              command: 'stop jellyfin',
              time: '14:33',
              lines: [
                ConsoleLine.status(
                  StatusKind.error,
                  'jellyfin servisini durdurma iznin yok. Sunucu sahibinden '
                  'izin iste.',
                ),
              ],
            ),
          ],
        ),
      ),
      ConsolePanel(
        place: ConsolePanelPlace.below,
        content: ConsoleSuggestions(
          chips: [
            for (final label in ['status', 'logs', 'restart', 'start', 'stop'])
              CommandChip(label: label, onTap: () => _input.text = label),
          ],
        ),
        controls: ConsoleInput(controller: _input, onSend: _input.clear),
      ),
      ConsolePanel(
        place: ConsolePanelPlace.below,
        content: const ConsoleQuestionText(
          title: 'minecraft durdurulsun mu?',
          text: 'Bu servisi kullananların bağlantısı kesilir.',
        ),
        controls: ConfirmButtons(
          label: 'Durdur',
          danger: true,
          onCancel: () {},
          onConfirm: () {},
        ),
      ),
    ],
  );
}

class _OverlaysSection extends StatelessWidget {
  const _OverlaysSection();

  @override
  Widget build(BuildContext context) {
    return _Section(
      'Yüzen katmanlar',
      children: [
        AppButton.secondary(
          label: 'Onay diyaloğunu aç',
          onPressed: () => showGlassDialog(
            context,
            title: 'minecraft durdurulsun mu?',
            message: 'Bu servisi kullananların bağlantısı kesilir.',
            confirmLabel: Strings.actionStop,
          ),
        ),
        AppButton.secondary(
          label: 'Uzun etiketli diyaloğu aç',
          onPressed: () => showGlassDialog(
            context,
            title: 'minecraft yeniden başlatılsın mı?',
            message: 'Servis kısa süre kullanılamaz.',
            confirmLabel: Strings.actionRestart,
          ),
        ),
        AppButton.secondary(
          label: 'Alt sayfayı aç',
          onPressed: () => showGlassSheet<void>(
            context,
            title: 'Sunucuyu düzenle',
            hasUnsavedChanges: () => true,
            content: (_) => const Column(
              spacing: AppSpacing.s16,
              children: [
                AppTextField(label: 'Sunucu adı', hint: 'Ev Sunucusu'),
                AppTextField(label: 'Açıklama', hint: 'Salondaki mini PC'),
              ],
            ),
            actions: (context) => [
              AppButton(
                label: 'Kaydet',
                onPressed: () => Navigator.of(context).pop(),
              ),
              AppButton.secondary(
                label: 'Ajan anahtarını iptal et',
                onPressed: () {},
              ),
              AppButton.quietDanger(label: 'Sunucuyu sil', onPressed: () {}),
            ],
          ),
        ),
        for (final (kind, message) in const [
          (SnackbarKind.success, 'Komut kuyruğa alındı'),
          (SnackbarKind.error, 'Bu eylem için yetkin yok (403)'),
          (
            SnackbarKind.info,
            'Ajan çevrimdışı. 5 dakika içinde bağlanmazsa komut iptal olur.',
          ),
        ])
          GestureDetector(
            onTap: () => showGlassSnackbar(context, message, kind: kind),
            child: GlassSnackbar(message: message, kind: kind),
          ),
      ],
    );
  }
}

class _CardsSection extends StatelessWidget {
  const _CardsSection();

  static const _cpu = [
    22.0, 26.0, 20.0, 28.0, 24.0, 31.0, 47.0, 78.0, 92.0, 88.0, 74.0, 78.0, //
  ];

  static const _hours = ['12:00', '14:00', '16:00', '18:00'];

  static const _online = StatusBadge(
    kind: StatusKind.success,
    label: 'Çevrimiçi',
  );
  static const _warning = StatusBadge(kind: StatusKind.warning, label: 'Uyarı');
  static const _offline = StatusBadge(
    kind: StatusKind.neutral,
    label: 'Çevrimdışı',
  );
  static const _pending = StatusBadge(
    kind: StatusKind.neutral,
    label: 'Eşleşme bekliyor',
    icon: AppIcons.clock,
  );

  static const _values = [('CPU', 34.0), ('RAM', 85.0), ('Disk', 91.0)];

  @override
  Widget build(BuildContext context) {
    return _Section(
      'Kartlar ve grafik',
      children: [
        CardCarousel(
          cards: [
            ServerCard.overview(
              key: const ValueKey('online'),
              name: 'Ev Sunucusu',
              subtitle: '12 gün çalışıyor',
              status: _online,
              meters: _values,
              details: const [('Sıcaklık', '54 °C'), ('Servisler', '3')],
              editLabel: 'Ev Sunucusu: Sunucuyu düzenle',
              onEdit: () {},
              onTap: () {},
            ),
            ServerCard.overview(
              key: const ValueKey('offline'),
              name: 'Atölye NAS',
              subtitle: '12 dk önce görüldü',
              status: _offline,
              isOffline: true,
              meters: _values,
              details: const [('Servisler', '1'), (null, '1 açık uyarı')],
              note: 'Ajan çevrimdışı. Komutlar 5 dakika kuyrukta bekler.',
              onTap: () {},
            ),
            const ServerCard.overview(
              key: ValueKey('pending'),
              name: 'Salondaki yeni sunucu',
              status: _pending,
              note: 'Sahibin eşleştirmesi bekleniyor.',
              noteIcon: AppIcons.clock,
            ),
          ],
        ),
        ServerCard(
          name: 'Ev Sunucusu',
          subtitle: '12 gün çalışıyor',
          status: _online,
          meters: const [('CPU', 34), ('RAM', 61), ('Disk', 72)],
          editLabel: 'Ev Sunucusu: Sunucuyu düzenle',
          onEdit: () {},
          onTap: () {},
        ),
        ServerCard(
          name: 'Atölye Mini PC',
          subtitle: '3 gün çalışıyor',
          status: _warning,
          meters: const [('RAM', 85), ('Disk', null)],
          onTap: () {},
        ),
        ServerCard(
          name: 'Atölye NAS',
          subtitle: '12 dk önce görüldü',
          status: _offline,
          isOffline: true,
          meters: const [('CPU', 12), ('RAM', 38), ('Disk', 94)],
          note: 'Ajan çevrimdışı. Komutlar 5 dakika kuyrukta bekler.',
          onTap: () {},
        ),
        const ServerCard(
          name: 'Salondaki yeni sunucu',
          status: _pending,
          note: 'Sahibin eşleştirmesi bekleniyor.',
        ),
        MetricCard(
          icon: AppIcons.cpu,
          label: 'CPU',
          value: '%78',
          chart: LineChart(
            semanticLabel:
                'CPU, son 6 saat, şu an yüzde 78, en yüksek yüzde 92',
            axisLabels: _hours,
            points: [
              for (final (index, value) in _cpu.indexed)
                ChartPoint(index.toDouble(), value),
            ],
          ),
        ),
        MetricCard(
          icon: AppIcons.thermometer,
          label: 'Sıcaklık',
          value: '76 °C',
          chart: LineChart(
            semanticLabel: 'Sıcaklık, son 6 saat, şu an 76 derece, kesintili',
            axisLabels: _hours,
            warning: true,
            minY: 17,
            maxY: 97,
            maxGap: 2,
            points: [
              for (final (index, value) in _cpu.indexed)
                if (index < 4 || index > 6) ChartPoint(index.toDouble(), value),
            ],
          ),
        ),
        MetricCard(
          icon: AppIcons.hardDrives,
          label: 'Disk',
          value: '%72',
          chart: LineChart(
            compact: true,
            semanticLabel: 'Disk, son 6 saat, şu an yüzde 72, yatay ölçü',
            axisLabels: _hours,
            points: [
              for (var i = 0; i < 12; i++) ChartPoint(i.toDouble(), 60.0 + i),
            ],
          ),
        ),
        MetricCard.overview(
          icon: AppIcons.cpu,
          label: 'CPU, son 24 saat',
          value: 'En yüksek %92',
          chart: LineChart(
            compact: true,
            semanticLabel:
                'CPU, son 24 saat, şu an yüzde 78, en yüksek yüzde 92',
            axisLabels: _hours,
            points: [
              for (final (index, value) in _cpu.indexed)
                ChartPoint(index.toDouble(), value),
            ],
          ),
          onTap: () {},
        ),
        const StatCardRow(
          cards: [
            StatCard(
              label: 'Çalışma süresi',
              value: '%99,8',
              caption: 'Son 30 gün',
            ),
            StatCard(
              label: 'Çevrimdışı',
              value: '1,2 sa',
              caption: 'Toplam süre',
            ),
          ],
        ),
      ],
    );
  }
}

class _RowsSection extends StatelessWidget {
  const _RowsSection();

  @override
  Widget build(BuildContext context) {
    return _Section(
      'Satırlar',
      children: [
        ServiceRow(
          name: 'minecraft',
          detail: 'itzg/minecraft-server · 2 GB RAM',
          badge: const StatusBadge(
            kind: StatusKind.success,
            label: 'Çalışıyor',
          ),
          onTap: () {},
          actions: [
            ServiceAction.stop(onPressed: () {}),
            ServiceAction.log(onPressed: () {}),
            ServiceAction.start(onPressed: () {}),
            ServiceAction.restart(onPressed: () {}),
          ],
        ),
        const ServiceRow(
          name: 'jellyfin',
          detail: 'jellyfin/jellyfin · 1,5 GB RAM',
          badge: StatusBadge(
            kind: StatusKind.warning,
            label: 'Yeniden başlıyor',
            icon: AppIcons.arrowClockwise,
          ),
          actions: [
            ServiceAction.log(onPressed: null),
            ServiceAction.stop(onPressed: null),
          ],
          statusText: 'Yürütülüyor…',
        ),
        const ServiceRow(
          name: 'nextcloud',
          detail: 'nextcloud:29-apache',
          badge: StatusBadge(
            kind: StatusKind.neutral,
            label: 'Durdu',
            icon: AppIcons.stop,
          ),
        ),
        SectionHeader(
          'Servisler',
          detail: '1/3 çalışıyor',
          trailing: AppLink.trailing(label: 'Tümü', onPressed: () {}),
        ),
        ListGroup(
          children: [
            ServiceCompactRow(
              name: 'nextcloud',
              badge: const StatusBadge(
                kind: StatusKind.neutral,
                label: 'Durdu',
                icon: AppIcons.stop,
              ),
              action: ServiceAction.start(onPressed: () {}),
              onTap: () {},
            ),
            ServiceCompactRow(
              name: 'jellyfin',
              badge: const StatusBadge(
                kind: StatusKind.neutral,
                label: 'Kuyrukta',
                icon: AppIcons.clock,
              ),
              statusText: 'Yeniden başlat · Kuyrukta',
              action: const ServiceAction.restart(onPressed: null),
              onTap: () {},
            ),
            ServiceCompactRow(
              name: 'minecraft',
              badge: const StatusBadge(
                kind: StatusKind.success,
                label: 'Çalışıyor',
              ),
              onTap: () {},
            ),
          ],
        ),
        const ListGroup(
          children: [
            CommandRow(
              badge: StatusBadge(kind: StatusKind.success, label: 'Tamamlandı'),
              title: 'minecraft · Başlat',
              detail: 'Emre, 2 sa önce',
            ),
            CommandRow(
              badge: StatusBadge(kind: StatusKind.error, label: 'Başarısız'),
              title: 'nextcloud · Yeniden başlat',
              detail: 'Başarısız, Levent, dün',
            ),
          ],
        ),
        AlertRow(
          kind: StatusKind.warning,
          title: 'CPU %92',
          severity: 'Uyarı',
          subtitle: 'Ev Sunucusu, 4 dk önce',
          onTap: () {},
          actions: [
            AppButton.secondary(label: 'Onayla', onPressed: () {}),
            AppButton(label: 'Çöz', onPressed: () {}),
          ],
        ),
        AlertRow(
          kind: StatusKind.error,
          title: 'Ajan çevrimdışı',
          severity: 'Kritik',
          subtitle: 'Atölye NAS, 12 dk önce',
          onTap: () {},
        ),
        const AlertRow(
          kind: StatusKind.success,
          title: 'Disk %88',
          severity: 'Çözüldü',
          subtitle: 'Ev Sunucusu, dün',
        ),
        FilterRow(
          chips: FilterChipWrap(
            children: [
              AppFilterChip(label: 'Açık', selected: true, onTap: () {}),
              AppFilterChip(label: 'Çözülen', selected: false, onTap: () {}),
            ],
          ),
          button: CompactButton(label: 'Uyarı kuralları', onTap: () {}),
        ),
        AppActionChip(
          icon: AppIcons.clock,
          label: 'Ön ayara dön',
          onTap: () {},
        ),
        SaveBar(changes: 2, onDiscard: () {}, onSave: () {}),
        HeaderLink(label: 'Tümünü okundu yap', onPressed: () {}),
        NotificationRow(
          title: 'CPU %92',
          body: 'Ev Sunucusu · son 5 dakikadır %90 üzerinde',
          time: '4 dk önce',
          isUnread: true,
          onTap: () {},
        ),
        const NotificationRow(
          title: 'Disk %88',
          body: 'Ev Sunucusu · son 5 dakikadır %85 üzerinde',
          time: 'dün',
          isUnread: false,
        ),
        const PageNote('Sayfanın altındaki açıklama.'),
        ListGroup(
          children: [
            const MemberRow(
              name: 'İpek Yılmaz',
              detail: 'Tüm yetkiler',
              role: 'Sahip',
              isOwner: true,
              isSelf: true,
            ),
            MemberRow(
              name: 'Deniz Korkmaz',
              detail: 'Özelleştirilmiş',
              role: 'Operatör',
              opens: true,
              onTap: () {},
            ),
            const MemberRow(name: 'Umut', detail: 'umut@example.com'),
          ],
        ),
        ListGroup(
          children: [
            ToggleRow(
              label: 'Uyarı bildirimleri',
              value: true,
              onChanged: (_) {},
            ),
            ToggleRow(
              label: 'Sessiz saatler',
              description: '23:00-07:00',
              value: false,
              onChanged: (_) {},
            ),
            const ToggleRow.locked(
              label: 'Denetim kaydı',
              description: 'Bu yetki sende yok',
            ),
            SettingRow(label: 'Durdur', value: '2 servis', onTap: () {}),
            const SettingRow(
              label: 'Başlat',
              value: 'Bu yetki sende yok',
              isLocked: true,
            ),
          ],
        ),
        ListGroup(
          children: [
            PermissionRow(
              label: 'Yeniden başlat',
              stateText: 'İzinli',
              value: true,
              onChanged: (_) {},
            ),
            PermissionRow(
              label: 'Log okuma',
              stateText: 'İzin yok',
              value: false,
              onChanged: (_) {},
            ),
            PermissionRow(
              label: 'CPU > %90 · 5 dk',
              stateText: 'Açık',
              value: true,
              onChanged: (_) {},
              onTap: () {},
            ),
          ],
        ),
        const ListGroup(
          children: [
            AuditRow(
              actorName: 'Deniz Korkmaz',
              sentence: 'Deniz Korkmaz, jellyfin servisini durdurmayı denedi',
              detail: '14:36',
              badge: StatusBadge(
                kind: StatusKind.error,
                label: 'Reddedildi (403)',
              ),
            ),
            AuditRow(
              actorName: null,
              sentence: 'Sistem, uyarıyı çözdü: CPU %92',
              detail: 'Ev Sunucusu · 14:32',
              badge: StatusBadge(kind: StatusKind.success, label: 'Başarılı'),
            ),
          ],
        ),
        ListGroup(
          children: [
            SettingRow(
              icon: AppIcons.chartLine,
              label: 'Metrikler',
              value: 'CPU, RAM, Disk',
              onTap: () {},
            ),
            const SettingRow(
              icon: AppIcons.clock,
              label: 'Başlangıç',
              value: '14:41 · 5 dk önce',
            ),
            SettingRow(
              icon: AppIcons.trash,
              label: 'Sunucuyu sil',
              danger: true,
              onTap: () {},
            ),
          ],
        ),
      ],
    );
  }
}
