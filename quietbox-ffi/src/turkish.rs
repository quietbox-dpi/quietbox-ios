//! Turkish for the English errors of the other crates that can reach the screen.

/// In this order, because some contain others.
const ERRORS: &[(&str, &str)] = &[
    ("empty strategy", "bayraklar boş olamaz"),
    ("unsupported option", "desteklenmeyen seçenek"),
    ("needs --split-pos or --tlsrec", "--split-pos veya --tlsrec gerekli"),
    ("more than 64 split positions", "en fazla 64 bölme konumu girilebilir"),
    ("invalid split position", "geçersiz bölme konumu"),
    ("invalid DoH address", "Geçersiz DoH adresi"),
    ("invalid DoT port", "Geçersiz DoT portu"),
    ("invalid DoT host", "Geçersiz DoT sunucusu"),
    ("expected https://…, tls://… or an IP address", "https://…, tls://… veya bir IP adresi girin"),
    ("Address already in use", "Port kullanımda"),
    ("Address in use", "Port kullanımda"),
    ("no answer", "yanıt yok"),
    ("answered", "yanıt geldi"),
    ("deadline has elapsed", "zaman aşımı"),
    ("Permission denied", "İzin verilmedi"),
    ("No space left on device", "Diskte yer kalmadı"),
];

/// Anything unknown stays as it is.
pub fn error(e: impl ToString) -> String {
    ERRORS.iter().fold(e.to_string(), |s, (english, turkish)| s.replace(english, turkish))
}
