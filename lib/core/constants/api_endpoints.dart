class ApiEndpoints {
  // Hostinger Storage & Web Admin Base URL
  static const String cpanelBaseUrl = 'https://rentalhub.primedigitsolutions.com';
  static const String uploadEndpoint = '/storage/upload.php';
  static const String uploadChunkEndpoint = '/storage/upload_chunk.php';
  static const String mediaEndpoint = '/storage/media.php';

  // Folders on cPanel Storage
  static const String folderKyc = 'kyc';
  static const String folderPayments = 'payments';
  static const String folderHandovers = 'handovers';
  static const String folderAgreements = 'agreements';
  static const String folderResources = 'resources';

  // Public hPanel folder for remotely updatable Login Hero PNGs
  // Upload `login-hero-1.png`, `login-hero-2.png`, `login-hero-3.png`
  // to `public_html/login-hero/` in Hostinger hPanel.
  static const String loginHeroFolder = 'login-hero';
  static const List<String> loginHeroUrls = [
    '$cpanelBaseUrl/$loginHeroFolder/login-hero-1.png',
    '$cpanelBaseUrl/$loginHeroFolder/login-hero-2.png',
    '$cpanelBaseUrl/$loginHeroFolder/login-hero-3.png',
  ];
}

