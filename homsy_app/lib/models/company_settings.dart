const String defaultLiveFirebaseEndpoint =
    'https://maxwin104-sync-default-rtdb.asia-southeast1.firebasedatabase.app/maxwin104.json';

class CompanySettings {
  final String companyName;
  final String accommodationName;
  final double allowancePerMember; // e.g. 250 Dirham
  final String currency; // 'AED'
  final int totalBathrooms;
  final int membersPerBathroom;
  final int laundryMembersPerDay;
  final String companyBankHolder;
  final String companyBankIban;
  final String companyBankAani;

  // New features & settings
  final int gasAlertDaysThreshold; // Requirement 3: customizer for alert trigger (e.g. 21 days)
  final bool privacyShieldEnabled; // Requirement 2: biometric/PIN lock for finances & QR
  final String privacyPin;
  final String cloudSyncProvider; // Requirement 1: Multi-device cloud sync (Live Hub, Firebase, Supabase)
  final String cloudAccommodationCode; // MAXWIN-104
  final String cloudSyncEndpoint; // Custom cloud endpoint (Firebase / Supabase / REST)
  final String cloudSyncStatus;
  final String? lastSyncedTime;
  final String accentPalette; // Requirement 7: purple, emerald, red, blue, amber
  final bool oledPitchBlack; // Requirement 6: Pure #070709 OLED mode
  final String soundChimeTone; // Requirement 4: completion chime tone
  final String hapticIntensity; // Requirement 4: Off, Light, Medium, Heavy
  final bool dutyReminderEnabled; // Requirement 19: duty reminder function
  final String dutyReminderTime; // e.g. 08:00 AM
  final bool autoWhatsappChoreReminders; // Automated cleaning/laundry WhatsApp alerts toggle
  final String githubReleaseRepo; // GitHub owner/repo for self-updating APK & Web APK download
  final String? lastUpdated; // Timestamp for conflict-free settings merging

  const CompanySettings({
    this.companyName = 'MAXWIN AUTO PARTS SHOP',
    this.accommodationName = 'MAXWIN Staff Accommodation',
    this.allowancePerMember = 250.0,
    this.currency = 'AED',
    this.totalBathrooms = 2,
    this.membersPerBathroom = 6,
    this.laundryMembersPerDay = 2,
    this.companyBankHolder = 'Nawas',
    this.companyBankIban = 'AE280331000001234567890',
    this.companyBankAani = '+971 50 888 1928',
    this.gasAlertDaysThreshold = 21,
    this.privacyShieldEnabled = false,
    this.privacyPin = '1040',
    this.cloudSyncProvider = 'Simulated Live Hub',
    this.cloudAccommodationCode = 'MAXWIN-104',
    this.cloudSyncEndpoint = defaultLiveFirebaseEndpoint,
    this.cloudSyncStatus = 'Live Synchronized',
    this.lastSyncedTime,
    this.accentPalette = 'purple',
    this.oledPitchBlack = true,
    this.soundChimeTone = 'Bright Success',
    this.hapticIntensity = 'Medium',
    this.dutyReminderEnabled = true,
    this.dutyReminderTime = '08:00 AM',
    this.autoWhatsappChoreReminders = false,
    this.githubReleaseRepo = '',
    this.lastUpdated,
  });

  CompanySettings copyWith({
    String? companyName,
    String? accommodationName,
    double? allowancePerMember,
    String? currency,
    int? totalBathrooms,
    int? membersPerBathroom,
    int? laundryMembersPerDay,
    String? companyBankHolder,
    String? companyBankIban,
    String? companyBankAani,
    int? gasAlertDaysThreshold,
    bool? privacyShieldEnabled,
    String? privacyPin,
    String? cloudSyncProvider,
    String? cloudAccommodationCode,
    String? cloudSyncEndpoint,
    String? cloudSyncStatus,
    String? lastSyncedTime,
    String? accentPalette,
    bool? oledPitchBlack,
    String? soundChimeTone,
    String? hapticIntensity,
    bool? dutyReminderEnabled,
    String? dutyReminderTime,
    bool? autoWhatsappChoreReminders,
    String? githubReleaseRepo,
    String? lastUpdated,
  }) {
    return CompanySettings(
      companyName: companyName ?? this.companyName,
      accommodationName: accommodationName ?? this.accommodationName,
      allowancePerMember: allowancePerMember ?? this.allowancePerMember,
      currency: currency ?? this.currency,
      totalBathrooms: totalBathrooms ?? this.totalBathrooms,
      membersPerBathroom: membersPerBathroom ?? this.membersPerBathroom,
      laundryMembersPerDay: laundryMembersPerDay ?? this.laundryMembersPerDay,
      companyBankHolder: companyBankHolder ?? this.companyBankHolder,
      companyBankIban: companyBankIban ?? this.companyBankIban,
      companyBankAani: companyBankAani ?? this.companyBankAani,
      gasAlertDaysThreshold: gasAlertDaysThreshold ?? this.gasAlertDaysThreshold,
      privacyShieldEnabled: privacyShieldEnabled ?? this.privacyShieldEnabled,
      privacyPin: privacyPin ?? this.privacyPin,
      cloudSyncProvider: cloudSyncProvider ?? this.cloudSyncProvider,
      cloudAccommodationCode: cloudAccommodationCode ?? this.cloudAccommodationCode,
      cloudSyncEndpoint: cloudSyncEndpoint ?? this.cloudSyncEndpoint,
      cloudSyncStatus: cloudSyncStatus ?? this.cloudSyncStatus,
      lastSyncedTime: lastSyncedTime ?? this.lastSyncedTime,
      accentPalette: accentPalette ?? this.accentPalette,
      oledPitchBlack: oledPitchBlack ?? this.oledPitchBlack,
      soundChimeTone: soundChimeTone ?? this.soundChimeTone,
      hapticIntensity: hapticIntensity ?? this.hapticIntensity,
      dutyReminderEnabled: dutyReminderEnabled ?? this.dutyReminderEnabled,
      dutyReminderTime: dutyReminderTime ?? this.dutyReminderTime,
      autoWhatsappChoreReminders: autoWhatsappChoreReminders ?? this.autoWhatsappChoreReminders,
      githubReleaseRepo: githubReleaseRepo ?? this.githubReleaseRepo,
      lastUpdated: lastUpdated ?? this.lastUpdated,
    );
  }

  Map<String, dynamic> toJson() => {
    'companyName': companyName,
    'accommodationName': accommodationName,
    'allowancePerMember': allowancePerMember,
    'currency': currency,
    'totalBathrooms': totalBathrooms,
    'membersPerBathroom': membersPerBathroom,
    'laundryMembersPerDay': laundryMembersPerDay,
    'companyBankHolder': companyBankHolder,
    'companyBankIban': companyBankIban,
    'companyBankAani': companyBankAani,
    'gasAlertDaysThreshold': gasAlertDaysThreshold,
    'privacyShieldEnabled': privacyShieldEnabled,
    'privacyPin': privacyPin,
    'cloudSyncProvider': cloudSyncProvider,
    'cloudAccommodationCode': cloudAccommodationCode,
    'cloudSyncEndpoint': cloudSyncEndpoint,
    'cloudSyncStatus': cloudSyncStatus,
    'lastSyncedTime': lastSyncedTime,
    'accentPalette': accentPalette,
    'oledPitchBlack': oledPitchBlack,
    'soundChimeTone': soundChimeTone,
    'hapticIntensity': hapticIntensity,
    'dutyReminderEnabled': dutyReminderEnabled,
    'dutyReminderTime': dutyReminderTime,
    'autoWhatsappChoreReminders': autoWhatsappChoreReminders,
    'githubReleaseRepo': githubReleaseRepo,
    'lastUpdated': lastUpdated,
  };

  factory CompanySettings.fromJson(Map<String, dynamic> json) => CompanySettings(
    companyName: json['companyName'] as String? ?? 'MAXWIN AUTO PARTS SHOP',
    accommodationName: json['accommodationName'] as String? ?? 'MAXWIN Staff Accommodation',
    allowancePerMember: (json['allowancePerMember'] as num?)?.toDouble() ?? 250.0,
    currency: json['currency'] as String? ?? 'AED',
    totalBathrooms: json['totalBathrooms'] as int? ?? 2,
    membersPerBathroom: json['membersPerBathroom'] as int? ?? 6,
    laundryMembersPerDay: json['laundryMembersPerDay'] as int? ?? 2,
    companyBankHolder: json['companyBankHolder'] as String? ?? 'Nawas',
    companyBankIban: json['companyBankIban'] as String? ?? 'AE280331000001234567890',
    companyBankAani: json['companyBankAani'] as String? ?? '+971 50 888 1928',
    gasAlertDaysThreshold: json['gasAlertDaysThreshold'] as int? ?? 21,
    privacyShieldEnabled: json['privacyShieldEnabled'] as bool? ?? false,
    privacyPin: json['privacyPin'] as String? ?? '1040',
    cloudSyncProvider: json['cloudSyncProvider'] as String? ?? 'Simulated Live Hub',
    cloudAccommodationCode: json['cloudAccommodationCode'] as String? ?? 'MAXWIN-104',
    cloudSyncEndpoint: (json['cloudSyncEndpoint'] is String && (json['cloudSyncEndpoint'] as String).trim().isNotEmpty)
        ? (json['cloudSyncEndpoint'] as String).trim()
        : defaultLiveFirebaseEndpoint,
    cloudSyncStatus: json['cloudSyncStatus'] as String? ?? 'Live Synchronized',
    lastSyncedTime: json['lastSyncedTime'] as String?,
    accentPalette: json['accentPalette'] as String? ?? 'purple',
    oledPitchBlack: json['oledPitchBlack'] as bool? ?? true,
    soundChimeTone: json['soundChimeTone'] as String? ?? 'Bright Success',
    hapticIntensity: json['hapticIntensity'] as String? ?? 'Medium',
    dutyReminderEnabled: json['dutyReminderEnabled'] as bool? ?? true,
    dutyReminderTime: json['dutyReminderTime'] as String? ?? '08:00 AM',
    autoWhatsappChoreReminders: json['autoWhatsappChoreReminders'] as bool? ?? false,
    githubReleaseRepo: json['githubReleaseRepo'] as String? ?? '',
    lastUpdated: json['lastUpdated'] as String?,
  );
}
