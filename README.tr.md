# quietbox-ios

[English](README.md) · Türkçe · [Русский](README.ru.md)

iPhone için quietbox: [quietbox-core](https://github.com/quietbox-dpi/quietbox-core) üzerine kurulu bir SwiftUI uygulaması. Mac'te Xcode ile, Linux'ta [xtool](https://github.com/xtool-org/xtool) ile derlenir. Arayüz Türkçe, İngilizce ve Rusçadır: iOS dilini izler, başka dillerde İngilizce gösterir ve iOS Ayarlar'da uygulamanın sayfasından değiştirilebilir.

## İndirme

CI iki imzasız `.ipa` dosyası derler. Kurmadan önce bunları kendiniz imzalayın, örneğin [AltStore](https://altstore.io) veya [SideStore](https://sidestore.io) ile. Bir sürüm yayımlandığında [sürümler sayfasında](https://github.com/quietbox-dpi/quietbox-ios/releases), ayrıca [CI iş akışının](https://github.com/quietbox-dpi/quietbox-ios/actions/workflows/ci.yml) her çalışmasının altında bulunurlar (GitHub girişi gerekir):

- `quietbox-local-proxy.ipa`: ücretsiz bir Apple Kimliği ile çalışır.
- `quietbox-paid.ipa`: sistem tünelini içerir, ücretli bir Apple Developer hesabı gerektirir.

Yalnızca birini derlemek için orada **Run workflow**'u kullanıp seçin. `v1.0.0` gibi bir etiket göndermek ikisini de içeren bir sürüm oluşturur.

## Potatso

Ücretsiz Apple hesabıyla quietbox'ın yanında ücretsiz [Potatso](https://apps.apple.com/app/id1239860606) uygulaması gerekir. Potatso, bütün uygulamalarınızın trafiğini hem Wi-Fi'de hem mobil veride quietbox'a gönderir. Bunu bir kez ayarlamanız yeterli. Ücretli derlemenin kendi tüneli olduğu için orada bu bölümü atlayabilirsiniz.

**İki uygulamayı da kurun**

1. Sitesindeki kılavuzu izleyerek iPhone'unuza AltStore veya SideStore kurun.
2. `quietbox-local-proxy.ipa` dosyasını indirin. AltStore veya SideStore'da **My Apps**'i açın, **+**'ya dokunup dosyayı seçin.
3. App Store'dan Potatso'yu kurun.

**Birbirine bağlayın**

4. quietbox'ı açıp kurulumun bitmesini bekleyin. Kurulum quietbox'ı açar ve **Uygulamaları bağla** sayfasını gösterir. Bu sayfaya sonra ana sayfadan da ulaşabilirsiniz.
5. **Potatso YAML'ını kopyala**'ya dokunun.
6. Potatso'da **Ana Sayfa › … › Bağlantı/Dosya ile İçe Aktar**'ı açın.
7. Metni Bağlantı alanına yapıştırıp **Devam**'a dokunun ve içe aktarın.
8. Çıkış Modu'nu **Kural** yapın.
9. Potatso'da **Kill Switch**'in kapalı olduğundan emin olun. Açıksa bağlantı döngüye girer ve internet kesilir.
10. Potatso'yu açın. iOS ilk seferde VPN yapılandırması eklemek için izin ister, izin verin.

Şimdi engelli bir siteyi açmayı deneyin.

**Sonrasında**

- Açarken önce quietbox'ı, sonra Potatso'yu başlatın. Kapatırken önce Potatso'yu durdurun.
- Hiçbir şey açılmıyorsa quietbox'ın hâlâ açık olduğuna bakın. Uygulama değiştiricide kaydırıp kapatırsanız durur ve Potatso'nun trafiği göndereceği bir yer kalmaz.
- quietbox'ta portu değiştirirseniz YAML'ı yeniden kopyalayıp içe aktarın.
- Ücretsiz Apple hesabıyla imzalanan uygulamalar 7 gün sonra açılmaz olur. Süre dolmadan quietbox'ı AltStore veya SideStore'da yenileyin.

## Denetim Merkezi

iOS 18 ve sonrasında iki derlemede de proxy'yi ya da tüneli açıp kapatan bir Denetim Merkezi öğesi vardır. quietbox'ı açın, kurulumu bitirip bir kez başlatın; sonra Denetim Merkezi'ni düzenleyin, **Denetim Ekle**'ye dokunup quietbox'ı arayın. Öğe, kendi App ID'si olan bir uygulama uzantısıdır; imzalama aracınıza uzantıları korumasını söyleyin.

Yerel proxy'de öğe uygulamayı arka planda başlatır. **Ayarlar**'da konum güncellemeleri seçili olsa bile uygulama, siz onu açana kadar sessizlik çalar. Tüneli iOS Ayarları'ndan açıp kapatırsanız öğe bir süre eski durumu gösterebilir.

## Mac'te derleme

Xcode 26 veya sonrası (iPhone Duo'nun tam ekranı için 27.1), [Rust](https://rustup.rs) ve [XcodeGen](https://github.com/yonaskolb/XcodeGen) gerekir:

    brew install xcodegen
    rustup target add aarch64-apple-ios aarch64-apple-ios-sim
    xcodegen
    open Quietbox.xcodeproj

Şemayı seçin: `Quietbox` ücretsiz derleme, `QuietboxPaid` tünelli olandır. Simülatör Apple silicon bir Mac ister, imza istemez. iPhone için `project.yml` içindeki `QB_BUNDLE_ID`'yi kendi kimliğinizle değiştirin, `xcodegen`'i yeniden çalıştırın ve Signing & Capabilities altında ekibinizi seçin; `QuietboxControl` için de seçin. `QuietboxPaid` için ekibi `QuietboxTunnel`'da da seçin ve `Support/Paid.entitlements` içindeki grubu değiştirin.

`make ipa` ve `make ipa PAID=1` imzasız dosyaları `build/` içine yazar.

## Linux'ta derleme

- `~/.local/opt/swift-6.4.4` içinde Swift 6.4, `~/.local/bin` içinde xtool
- iOS SDK'sı: `xtool sdk install Xcode_27.1.xip`
- `rustup target add aarch64-apple-ios`
- `clang` ve `llvm-ar` (TLS kütüphanesinin C kodu için)

## Ücretsiz Apple Kimliği: yerel proxy

Linux'ta:

    xtool setup     # bir kez
    make run        # derler, imzalar ve bağlı iPhone'a kurar
    make            # ya da yalnızca imzasız xtool/QuietboxApp.ipa

İlk açılış kurulumu çalıştırır (sonra **Ayarlar** → **Kurulum** altında) ve ardından proxy'yi başlatır. `127.0.0.1:6767` üzerinde dinler (SOCKS5 ve HTTP CONNECT). iOS oraya kendiliğinden bir şey göndermez, bunu [Potatso](#potatso) yapar.

YAML, UDP dahil her şeyi quietbox'a gönderen bir Clash yapılandırmasıdır. quietbox'ın kendi bağlantıları Wi-Fi'ye veya mobil veriye bağlı olduğundan VPN onları geri göndermez. Kill Switch ("include all networks") açıkken onları yine de yakalar ve döngü oluşur. Potatso `127.0.0.1` üzerindeki bir aktarıcıya gönderemediği için UDP aktarıcısı `::1` üzerindedir; bunun için IPv6'lı bir ağ gerekmez.

iOS arka plandaki uygulamaları askıya alır; bu yüzden uygulama çalışmayı sürdürmek için sessizlik çalar. **Ayarlar** bunu konum güncellemelerine çevirebilir; bunlar sese dokunmaz ama daha çok pil harcar, konumun kendisi hiç okunmaz. Uygulamayı kaydırıp kapatmak proxy'yi durdurur.

## Ücretli Apple Developer hesabı: sistem tüneli

    make ipa PAID=1

Linux'ta bu, `QuietboxTunnel` uzantısını ve `Support/Paid.entitlements` içindeki yetkileri ekleyen `xtool.paid.yml`'i kullanır.

**xtool (1.26.0) bunu sizin için imzalayamaz.** Network Extension yetkisini istemediğinden `make run PAID=1` reddedilir. `.ipa`'yı kendiniz imzalayın:

1. developer.apple.com'da iki App ID oluşturun (`io.github.quietbox-dpi.ios` ve aynısının `.QuietboxTunnel` eklisi); ikisinde de Network Extensions ve ortak bir App Group olsun. Bunları gerektirmeyen, `.QuietboxControl` ekli üçüncü bir tane daha oluşturun.
2. Her biri için bir geliştirme profili oluşturun.
3. Uygulamayı ve uzantıları bu profillerle yeniden imzalayın (örneğin [zsign](https://github.com/zhlynn/zsign) veya Mac'te `codesign` ile).

Başka kimlikler kullanırsanız iki `xtool*.yml` dosyasındaki `bundleID`'yi ve `Support/Paid.entitlements` içindeki grubu değiştirin.

Tünel paket yönlendirmez. Aynı proxy'yi uzantının içinde çalıştırır ve DNS sunucunuzla birlikte sistemin HTTP/HTTPS proxy'si olarak ayarlar. Sistem proxy'sini yok sayan uygulamalar yalnızca DNS değişikliğini alır. Tünel kurulamazsa uygulama yerel proxy'ye döner.

## Sınırlar

- Kurulum TCP için bir strateji bulur. UDP için yalnızca, Discord ve Roblox sunucularına sorarak çöp paketlerin TTL'ini arar: SOCKS5 UDP'de her IPv4 adresine giden ilk datagramdan önce her zaman altı çöp datagram gönderilir. IPv6 değiştirilmeden aktarılır. Üzerinden gönderilen DNS'i sizin DNS sunucunuz yanıtlar. QUIC (UDP 443) de aktarılır; sağlayıcının onu hâlâ engellediği yerde uygulamaların kendileri TCP'ye dönmesi gerekir.

## Geliştirme

    make test       # bilgisayarda Rust testleri ve vurgu rengi denetimi
    ./scripts/build-ios-lib.sh check
    ./scripts/build-fonts.py    # Material.swift'e simge ekledikten sonra; fonttools gerekir

`Support/Fonts` içindeki yazı tipleri Roboto (OFL) ve Material Symbols'ın (Apache 2.0) alt kümeleridir.
