//! What the user reads, in the language the app sets.
use std::sync::Mutex;

#[derive(Clone, Copy)]
pub enum Lang { Tr, En, Ru }

static LANG: Mutex<Lang> = Mutex::new(Lang::Tr);

pub fn lang() -> Lang {
    *LANG.lock().unwrap()
}

/// Anything but Turkish and Russian is English.
pub fn set(code: &str) {
    *LANG.lock().unwrap() = match code {
        "tr" => Lang::Tr,
        "ru" => Lang::Ru,
        _ => Lang::En,
    };
}

/// `format!` with the text in Turkish, English and Russian.
macro_rules! tr {
    ($tr:literal, $en:literal, $ru:literal $(, $arg:expr)* $(,)?) => {
        match $crate::i18n::lang() {
            $crate::i18n::Lang::Tr => format!($tr $(, $arg)*),
            $crate::i18n::Lang::En => format!($en $(, $arg)*),
            $crate::i18n::Lang::Ru => format!($ru $(, $arg)*),
        }
    };
}
pub(crate) use tr;

/// The English errors of the other crates that can reach the screen, in Turkish and in Russian. In this order, because
/// some contain others.
const ERRORS: &[(&str, &str, &str)] = &[
    ("empty strategy", "bayraklar boş olamaz", "флаги не могут быть пустыми"),
    ("unsupported option", "desteklenmeyen seçenek", "неподдерживаемый параметр"),
    ("needs --split-pos or --tlsrec", "--split-pos veya --tlsrec gerekli", "нужен --split-pos или --tlsrec"),
    ("more than 64 split positions", "en fazla 64 bölme konumu girilebilir", "можно указать не более 64 позиций разбиения"),
    ("invalid split position", "geçersiz bölme konumu", "неверная позиция разбиения"),
    ("invalid DoH address", "Geçersiz DoH adresi", "Неверный адрес DoH"),
    ("invalid DoT port", "Geçersiz DoT portu", "Неверный порт DoT"),
    ("invalid DoT host", "Geçersiz DoT sunucusu", "Неверный сервер DoT"),
    ("expected https://…, tls://… or an IP address", "https://…, tls://… veya bir IP adresi girin", "введите https://…, tls://… или IP-адрес"),
    ("Address already in use", "Port kullanımda", "Порт занят"),
    ("Address in use", "Port kullanımda", "Порт занят"),
    ("no answer", "yanıt yok", "нет ответа"),
    ("answered", "yanıt geldi", "получен ответ"),
    ("deadline has elapsed", "zaman aşımı", "время ожидания истекло"),
    ("Permission denied", "İzin verilmedi", "Доступ запрещён"),
    ("No space left on device", "Diskte yer kalmadı", "На диске нет места"),
];

/// Anything unknown stays as it is.
pub fn error(e: impl ToString) -> String {
    let lang = lang();
    ERRORS.iter().fold(e.to_string(), |s, (en, tr, ru)| match lang {
        Lang::Tr => s.replace(en, tr),
        Lang::En => s,
        Lang::Ru => s.replace(en, ru),
    })
}
