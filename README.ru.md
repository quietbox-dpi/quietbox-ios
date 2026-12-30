# quietbox-ios

[English](README.md) · [Türkçe](README.tr.md) · Русский

quietbox для iPhone: приложение SwiftUI на основе [quietbox-core](https://github.com/quietbox-dpi/quietbox-core). Собирается в Xcode на Mac или с помощью [xtool](https://github.com/xtool-org/xtool) в Linux. Интерфейс на турецком, английском и русском: он следует языку iOS, для остальных языков — английский, и его можно изменить на странице приложения в Настройках iOS.

## Загрузка

CI собирает два неподписанных файла `.ipa`. Перед установкой подпишите их сами, например с помощью AltStore или Sideloadly. После выхода версии они есть на [странице выпусков](https://github.com/quietbox-dpi/quietbox-ios/releases), а также под каждым запуском [процесса CI](https://github.com/quietbox-dpi/quietbox-ios/actions/workflows/ci.yml) (нужен вход в GitHub):

- `quietbox-local-proxy.ipa`: работает с бесплатным Apple ID.
- `quietbox-paid.ipa`: содержит системный туннель, нужен платный аккаунт Apple Developer.

Чтобы собрать только один, нажмите там **Run workflow** и выберите его. Отправка тега вида `v1.0.0` создаёт выпуск с обоими.

## Сборка на Mac

Нужны Xcode 26 или новее (27.1 для полного экрана iPhone Duo), [Rust](https://rustup.rs) и [XcodeGen](https://github.com/yonaskolb/XcodeGen):

    brew install xcodegen
    rustup target add aarch64-apple-ios aarch64-apple-ios-sim
    xcodegen
    open Quietbox.xcodeproj

Выберите схему: `Quietbox` — бесплатная сборка, `QuietboxPaid` — сборка с туннелем. Симулятору нужен Mac на Apple silicon, подпись не нужна. Для iPhone укажите свой идентификатор в `QB_BUNDLE_ID` в `project.yml`, снова запустите `xcodegen` и выберите команду в разделе Signing & Capabilities. Для `QuietboxPaid` выберите её и у `QuietboxTunnel` и измените группу в `Support/Paid.entitlements`.

`make ipa` и `make ipa PAID=1` записывают неподписанные файлы в `build/`.

## Сборка в Linux

- Swift 6.4 в `~/.local/opt/swift-6.4.4`, xtool в `~/.local/bin`
- iOS SDK: `xtool sdk install Xcode_27.1.xip`
- `rustup target add aarch64-apple-ios`
- `clang` и `llvm-ar` (для кода на C в библиотеке TLS)

## Бесплатный Apple ID: локальный прокси

В Linux:

    xtool setup     # один раз
    make run        # собрать, подписать и установить на подключённый iPhone
    make            # или только xtool/QuietboxApp.ipa, без подписи

При первом запуске выполняется настройка (позже она в разделе **Настройки** → **Настройка**), затем запускается прокси. Он слушает `127.0.0.1:6767` (SOCKS5 и HTTP CONNECT). Сама iOS ничего туда не отправляет:

- **Wi-Fi**: Настройки → Wi-Fi → ваша сеть → Прокси HTTP → Вручную, `127.0.0.1`, порт `6767`. Отключите это, когда остановите quietbox. Не действует для мобильных данных.
- **Potatso**: на главном экране откройте **Подключить приложения** и нажмите **Скопировать YAML для Potatso**, затем вставьте его в Potatso в разделе … → Import via Link/File. Это конфигурация Clash, которая отправляет в quietbox всё, включая UDP. VPN не возвращает в quietbox его собственные соединения, потому что они привязаны к Wi-Fi или мобильным данным. Держите Kill Switch («include all networks») выключенным: он всё равно их перехватывает, и они зацикливаются. Ретранслятор UDP находится на `::1`, потому что Potatso не может отправлять на `127.0.0.1`; сеть с IPv6 для этого не нужна.
- **Другие приложения** с SOCKS5 или HTTP CONNECT: `127.0.0.1:6767`. Для UDP приложение должно принимать адрес IPv6 в ответе SOCKS5.

iOS приостанавливает фоновые приложения, поэтому приложение воспроизводит тишину, чтобы продолжать работу. В разделе **Настройки** можно переключиться на обновления геолокации: они не затрагивают звук, но расходуют больше заряда; само местоположение никогда не считывается. Если смахнуть приложение, прокси остановится.

## Платный аккаунт Apple Developer: системный туннель

    make ipa PAID=1

В Linux используется `xtool.paid.yml`, который добавляет расширение `QuietboxTunnel` и права из `Support/Paid.entitlements`.

**xtool (1.26.0) не может подписать это за вас.** Он не запрашивает возможность Network Extension, поэтому `make run PAID=1` отклоняется. Подпишите `.ipa` сами:

1. На developer.apple.com создайте два App ID (`org.quietbox.ios` и такой же с `.QuietboxTunnel`), оба с Network Extensions и одной общей App Group.
2. Создайте для каждого профиль разработки.
3. Переподпишите приложение и расширение этими профилями (например, с помощью [zsign](https://github.com/zhlynn/zsign) или `codesign` на Mac).

Если идентификаторы другие, измените `bundleID` в обоих `xtool*.yml` и группу в `Support/Paid.entitlements`.

Туннель не маршрутизирует пакеты. Он запускает тот же прокси внутри расширения и задаёт его системным прокси HTTP/HTTPS вместе с вашим DNS-сервером. Приложения, которые игнорируют системный прокси, получают только смену DNS. Если туннель не удаётся настроить, приложение переходит на локальный прокси.

## Ограничения

- Настройка находит стратегию для TCP. Для UDP она лишь подбирает TTL мусорных пакетов, обращаясь к серверам Discord и Roblox: в SOCKS5 UDP перед первой датаграммой на каждый адрес IPv4 всегда отправляются шесть мусорных. IPv6 передаётся без изменений. На запросы DNS, отправленные через него, отвечает ваш DNS-сервер. QUIC (UDP 443) тоже передаётся; там, где провайдер всё равно его блокирует, приложения должны сами перейти на TCP.

## Разработка

    make test       # тесты Rust и проверка цвета акцента, на компьютере
    ./scripts/build-ios-lib.sh check
    ./scripts/build-fonts.py    # после добавления значка в Material.swift; нужен fonttools

Шрифты в `Support/Fonts` — подмножества Roboto (OFL) и Material Symbols (Apache 2.0).
