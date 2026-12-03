import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 优享版的外观与交互偏好。
///
/// 所有项都保存在本机，改完立即生效，不需要重启。这里只放「界面层」的
/// 个性化内容；账号、会员模式、昵称头像仍由各自的状态类管理。
class UyouPreferences {
  const UyouPreferences({
    this.bottomBarStyle = 'floating',
    this.bottomBarLabels = true,
    this.bottomBarCompact = false,
    this.glassOpacity = 0.88,
    this.glassBlur = 26,
    this.cornerRadius = 22,
    this.textScale = 1,
    this.coverStyle = 'aurora',
    this.homeHero = true,
    this.homeGreeting = true,
    this.homeQuick = true,
    this.homeRecent = true,
    this.quickUpload = true,
    this.quickPhoto = true,
    this.quickFolder = true,
    this.quickAll = true,
    this.quickAudio = false,
    this.quickDoc = false,
    this.quickArchive = false,
    this.profileStats = true,
    this.avatarRing = true,
    this.defaultGrid = false,
    this.defaultSort = 'name',
    this.showExtensions = true,
    this.compactList = false,
    this.animations = true,
    this.haptics = true,
    this.downloadLimitKbps = 0,
    this.uploadLimitKbps = 0,
    this.chunkSizeMb = 8,
    this.autoZipUnsupported = true,
    this.vipTitle = '优享会员',
    this.spaceLabel = '10T',
    this.fileLabel = '10GB',
    this.speedLabel = '不限速',
    this.showVipCard = true,
    this.showBenefitSpace = true,
    this.showBenefitFile = true,
    this.showBenefitSpeed = true,
    this.showBenefitRecycle = true,
    this.showBenefitPreview = true,
    this.showBenefitBatch = true,
  });

  final String bottomBarStyle; // floating / docked / minimal
  final bool bottomBarLabels;
  final bool bottomBarCompact;
  final double glassOpacity;
  final double glassBlur;
  final double cornerRadius;
  final double textScale;
  final String coverStyle; // aurora / ocean / sunset / mono
  final bool homeHero;
  final bool homeGreeting;
  final bool homeQuick;
  final bool homeRecent;
  final bool quickUpload;
  final bool quickPhoto;
  final bool quickFolder;
  final bool quickAll;
  final bool quickAudio;
  final bool quickDoc;
  final bool quickArchive;
  final bool profileStats;
  final bool avatarRing;
  final bool defaultGrid;
  final String defaultSort; // name / size / time
  final bool showExtensions;
  final bool compactList;
  final bool animations;
  final bool haptics;

  /// 0 = 不限速，单位 KB/s。
  final int downloadLimitKbps;
  final int uploadLimitKbps;

  /// 七牛分片大小（MB），官方限制最小 4MB。
  final int chunkSizeMb;

  /// 不在支持格式清单里的文件，上传前自动打包成 zip。
  final bool autoZipUnsupported;

  /// 会员权益的展示文案。只影响界面显示，不改变服务端真实权益。
  final String vipTitle;
  final String spaceLabel;
  final String fileLabel;
  final String speedLabel;

  /// 会员卡与各项权益是否显示。
  final bool showVipCard;
  final bool showBenefitSpace;
  final bool showBenefitFile;
  final bool showBenefitSpeed;
  final bool showBenefitRecycle;
  final bool showBenefitPreview;
  final bool showBenefitBatch;

  static const UyouPreferences defaults = UyouPreferences();

  static final ValueNotifier<UyouPreferences> notifier =
      ValueNotifier<UyouPreferences>(defaults);
  static UyouPreferences get current => notifier.value;

  static const _prefix = 'uyou.ui.';

  UyouPreferences copyWith({
    String? bottomBarStyle,
    bool? bottomBarLabels,
    bool? bottomBarCompact,
    double? glassOpacity,
    double? glassBlur,
    double? cornerRadius,
    double? textScale,
    String? coverStyle,
    bool? homeHero,
    bool? homeGreeting,
    bool? homeQuick,
    bool? homeRecent,
    bool? quickUpload,
    bool? quickPhoto,
    bool? quickFolder,
    bool? quickAll,
    bool? quickAudio,
    bool? quickDoc,
    bool? quickArchive,
    bool? profileStats,
    bool? avatarRing,
    bool? defaultGrid,
    String? defaultSort,
    bool? showExtensions,
    bool? compactList,
    bool? animations,
    bool? haptics,
    int? downloadLimitKbps,
    int? uploadLimitKbps,
    int? chunkSizeMb,
    bool? autoZipUnsupported,
    String? vipTitle,
    String? spaceLabel,
    String? fileLabel,
    String? speedLabel,
    bool? showVipCard,
    bool? showBenefitSpace,
    bool? showBenefitFile,
    bool? showBenefitSpeed,
    bool? showBenefitRecycle,
    bool? showBenefitPreview,
    bool? showBenefitBatch,
  }) => UyouPreferences(
    bottomBarStyle: bottomBarStyle ?? this.bottomBarStyle,
    bottomBarLabels: bottomBarLabels ?? this.bottomBarLabels,
    bottomBarCompact: bottomBarCompact ?? this.bottomBarCompact,
    glassOpacity: glassOpacity ?? this.glassOpacity,
    glassBlur: glassBlur ?? this.glassBlur,
    cornerRadius: cornerRadius ?? this.cornerRadius,
    textScale: textScale ?? this.textScale,
    coverStyle: coverStyle ?? this.coverStyle,
    homeHero: homeHero ?? this.homeHero,
    homeGreeting: homeGreeting ?? this.homeGreeting,
    homeQuick: homeQuick ?? this.homeQuick,
    homeRecent: homeRecent ?? this.homeRecent,
    quickUpload: quickUpload ?? this.quickUpload,
    quickPhoto: quickPhoto ?? this.quickPhoto,
    quickFolder: quickFolder ?? this.quickFolder,
    quickAll: quickAll ?? this.quickAll,
    quickAudio: quickAudio ?? this.quickAudio,
    quickDoc: quickDoc ?? this.quickDoc,
    quickArchive: quickArchive ?? this.quickArchive,
    profileStats: profileStats ?? this.profileStats,
    avatarRing: avatarRing ?? this.avatarRing,
    defaultGrid: defaultGrid ?? this.defaultGrid,
    defaultSort: defaultSort ?? this.defaultSort,
    showExtensions: showExtensions ?? this.showExtensions,
    compactList: compactList ?? this.compactList,
    animations: animations ?? this.animations,
    haptics: haptics ?? this.haptics,
    downloadLimitKbps: downloadLimitKbps ?? this.downloadLimitKbps,
    uploadLimitKbps: uploadLimitKbps ?? this.uploadLimitKbps,
    chunkSizeMb: chunkSizeMb ?? this.chunkSizeMb,
    autoZipUnsupported: autoZipUnsupported ?? this.autoZipUnsupported,
    vipTitle: vipTitle ?? this.vipTitle,
    spaceLabel: spaceLabel ?? this.spaceLabel,
    fileLabel: fileLabel ?? this.fileLabel,
    speedLabel: speedLabel ?? this.speedLabel,
    showVipCard: showVipCard ?? this.showVipCard,
    showBenefitSpace: showBenefitSpace ?? this.showBenefitSpace,
    showBenefitFile: showBenefitFile ?? this.showBenefitFile,
    showBenefitSpeed: showBenefitSpeed ?? this.showBenefitSpeed,
    showBenefitRecycle: showBenefitRecycle ?? this.showBenefitRecycle,
    showBenefitPreview: showBenefitPreview ?? this.showBenefitPreview,
    showBenefitBatch: showBenefitBatch ?? this.showBenefitBatch,
  );

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      notifier.value = UyouPreferences(
        bottomBarStyle: p.getString('${_prefix}bottom_style') ?? 'floating',
        bottomBarLabels: p.getBool('${_prefix}bottom_labels') ?? true,
        bottomBarCompact: p.getBool('${_prefix}bottom_compact') ?? false,
        glassOpacity: p.getDouble('${_prefix}glass_opacity') ?? 0.88,
        glassBlur: p.getDouble('${_prefix}glass_blur') ?? 26,
        cornerRadius: p.getDouble('${_prefix}corner_radius') ?? 22,
        textScale: p.getDouble('${_prefix}text_scale') ?? 1,
        coverStyle: p.getString('${_prefix}cover_style') ?? 'aurora',
        homeHero: p.getBool('${_prefix}home_hero') ?? true,
        homeGreeting: p.getBool('${_prefix}home_greeting') ?? true,
        homeQuick: p.getBool('${_prefix}home_quick') ?? true,
        homeRecent: p.getBool('${_prefix}home_recent') ?? true,
        quickUpload: p.getBool('${_prefix}quick_upload') ?? true,
        quickPhoto: p.getBool('${_prefix}quick_photo') ?? true,
        quickFolder: p.getBool('${_prefix}quick_folder') ?? true,
        quickAll: p.getBool('${_prefix}quick_all') ?? true,
        quickAudio: p.getBool('${_prefix}quick_audio') ?? false,
        quickDoc: p.getBool('${_prefix}quick_doc') ?? false,
        quickArchive: p.getBool('${_prefix}quick_archive') ?? false,
        profileStats: p.getBool('${_prefix}profile_stats') ?? true,
        avatarRing: p.getBool('${_prefix}avatar_ring') ?? true,
        defaultGrid: p.getBool('${_prefix}default_grid') ?? false,
        defaultSort: p.getString('${_prefix}default_sort') ?? 'name',
        showExtensions: p.getBool('${_prefix}show_extensions') ?? true,
        compactList: p.getBool('${_prefix}compact_list') ?? false,
        animations: p.getBool('${_prefix}animations') ?? true,
        haptics: p.getBool('${_prefix}haptics') ?? true,
        downloadLimitKbps: p.getInt('${_prefix}download_limit_kbps') ?? 0,
        uploadLimitKbps: p.getInt('${_prefix}upload_limit_kbps') ?? 0,
        chunkSizeMb: p.getInt('${_prefix}chunk_size_mb') ?? 8,
        autoZipUnsupported:
            p.getBool('${_prefix}auto_zip_unsupported') ?? true,
        vipTitle: p.getString('${_prefix}vip_title') ?? '优享会员',
        spaceLabel: p.getString('${_prefix}space_label') ?? '10T',
        fileLabel: p.getString('${_prefix}file_label') ?? '10GB',
        speedLabel: p.getString('${_prefix}speed_label') ?? '不限速',
        showVipCard: p.getBool('${_prefix}show_vip_card') ?? true,
        showBenefitSpace: p.getBool('${_prefix}benefit_space') ?? true,
        showBenefitFile: p.getBool('${_prefix}benefit_file') ?? true,
        showBenefitSpeed: p.getBool('${_prefix}benefit_speed') ?? true,
        showBenefitRecycle: p.getBool('${_prefix}benefit_recycle') ?? true,
        showBenefitPreview: p.getBool('${_prefix}benefit_preview') ?? true,
        showBenefitBatch: p.getBool('${_prefix}benefit_batch') ?? true,
      );
    } catch (_) {
      notifier.value = defaults;
    }
  }

  /// 保存一份新的偏好；写入失败也先让界面生效。
  static Future<void> save(UyouPreferences value) async {
    notifier.value = value;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('${_prefix}bottom_style', value.bottomBarStyle);
      await p.setBool('${_prefix}bottom_labels', value.bottomBarLabels);
      await p.setBool('${_prefix}bottom_compact', value.bottomBarCompact);
      await p.setDouble('${_prefix}glass_opacity', value.glassOpacity);
      await p.setDouble('${_prefix}glass_blur', value.glassBlur);
      await p.setDouble('${_prefix}corner_radius', value.cornerRadius);
      await p.setDouble('${_prefix}text_scale', value.textScale);
      await p.setString('${_prefix}cover_style', value.coverStyle);
      await p.setBool('${_prefix}home_hero', value.homeHero);
      await p.setBool('${_prefix}home_greeting', value.homeGreeting);
      await p.setBool('${_prefix}home_quick', value.homeQuick);
      await p.setBool('${_prefix}home_recent', value.homeRecent);
      await p.setBool('${_prefix}quick_upload', value.quickUpload);
      await p.setBool('${_prefix}quick_photo', value.quickPhoto);
      await p.setBool('${_prefix}quick_folder', value.quickFolder);
      await p.setBool('${_prefix}quick_all', value.quickAll);
      await p.setBool('${_prefix}quick_audio', value.quickAudio);
      await p.setBool('${_prefix}quick_doc', value.quickDoc);
      await p.setBool('${_prefix}quick_archive', value.quickArchive);
      await p.setBool('${_prefix}profile_stats', value.profileStats);
      await p.setBool('${_prefix}avatar_ring', value.avatarRing);
      await p.setBool('${_prefix}default_grid', value.defaultGrid);
      await p.setString('${_prefix}default_sort', value.defaultSort);
      await p.setBool('${_prefix}show_extensions', value.showExtensions);
      await p.setBool('${_prefix}compact_list', value.compactList);
      await p.setBool('${_prefix}animations', value.animations);
      await p.setBool('${_prefix}haptics', value.haptics);
      await p.setInt('${_prefix}download_limit_kbps', value.downloadLimitKbps);
      await p.setInt('${_prefix}upload_limit_kbps', value.uploadLimitKbps);
      await p.setInt('${_prefix}chunk_size_mb', value.chunkSizeMb);
      await p.setBool(
        '${_prefix}auto_zip_unsupported',
        value.autoZipUnsupported,
      );
      await p.setString('${_prefix}vip_title', value.vipTitle);
      await p.setString('${_prefix}space_label', value.spaceLabel);
      await p.setString('${_prefix}file_label', value.fileLabel);
      await p.setString('${_prefix}speed_label', value.speedLabel);
      await p.setBool('${_prefix}show_vip_card', value.showVipCard);
      await p.setBool('${_prefix}benefit_space', value.showBenefitSpace);
      await p.setBool('${_prefix}benefit_file', value.showBenefitFile);
      await p.setBool('${_prefix}benefit_speed', value.showBenefitSpeed);
      await p.setBool('${_prefix}benefit_recycle', value.showBenefitRecycle);
      await p.setBool('${_prefix}benefit_preview', value.showBenefitPreview);
      await p.setBool('${_prefix}benefit_batch', value.showBenefitBatch);
    } catch (_) {}
  }

  static Future<void> reset() => save(defaults);
}
