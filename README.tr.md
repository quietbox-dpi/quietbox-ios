# quietbox-ios

[English](README.md) · Türkçe · [Русский](README.ru.md)

iPhone için quietbox: [quietbox-core](https://github.com/quietbox-dpi/quietbox-core) üzerine kurulu bir SwiftUI uygulaması. Mac'te Xcode ile, Linux'ta [xtool](https://github.com/xtool-org/xtool) ile derlenir. Arayüz Türkçe, İngilizce ve Rusçadır: iOS dilini izler, başka dillerde İngilizce gösterir ve iOS Ayarlar'da uygulamanın sayfasından değiştirilebilir.

## İndirme

CI iki imzasız `.ipa` dosyası derler. Kurmadan önce bunları kendiniz imzalayın, örneğin AltStore veya Sideloadly ile. Bir sürüm yayımlandığında [sürümler sayfasında](https://github.com/quietbox-dpi/quietbox-ios/releases), ayrıca [CI iş akışının](https://github.com/quietbox-dpi/quietbox-ios/actions/workflows/ci.yml) her çalışmasının altında bulunurlar (GitHub girişi gerekir):

- `quietbox-local-proxy.ipa`: ücretsiz bir Apple Kimliği ile çalışır.
- `quietbox-paid.ipa`: sistem tünelini içerir, ücretli bir Apple Developer hesabı gerektirir.

Yalnızca birini derlemek için orada **Run workflow**'u kullanıp seçin. `v1.0.0` gibi bir etiket göndermek ikisini de içeren bir sürüm oluşturur.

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

İlk açılış kurulumu çalıştırır (sonra **Ayarlar** → **Kurulum** altında) ve ardından proxy'yi başlatır. `127.0.0.1:6767` üzerinde dinler (SOCKS5 ve HTTP CONNECT). iOS oraya kendiliğinden bir şey göndermez:

- **Wi-Fi**: Ayarlar → Wi-Fi → ağınız → HTTP Proxy → Elle, `127.0.0.1`, port `6767`. quietbox'ı durdurduğunuzda bunu yeniden kapatın. Mobil veriyi kapsamaz.
- **Potatso**: ana sayfada **Uygulamaları bağla**'yı açıp **Potatso YAML'ını kopyala**'ya dokunun, sonra Potatso'da … → Bağlantı/Dosya ile İçe Aktar altına yapıştırın. Bu, UDP dahil her şeyi quietbox'a gönderen bir Clash yapılandırmasıdır. quietbox'ın kendi bağlantıları Wi-Fi'ye veya mobil veriye bağlı olduğundan VPN onları geri göndermez. Kill Switch'i ("include all networks") kapalı tutun; açıkken onları yine de yakalar ve döngü oluşur. Potatso `127.0.0.1` üzerindeki bir aktarıcıya gönderemediği için UDP aktarıcısı `::1` üzerindedir; bunun için IPv6'lı bir ağ gerekmez.
- SOCKS5 veya HTTP CONNECT destekleyen **diğer uygulamalar**: `127.0.0.1:6767`. UDP için uygulamanın SOCKS5 yanıtında IPv6 adresi kabul etmesi gerekir.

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
