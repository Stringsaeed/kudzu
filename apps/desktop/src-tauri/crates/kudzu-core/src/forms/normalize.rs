//! Label normalization shared by the dictionary and by select-option comparison.
//!
//! The extension ports this function. Keep the steps in this order.

use unicode_normalization::UnicodeNormalization;

/// Folds `input` into the form the field dictionary compares.
///
/// NFKC, then a split of camelCase, then lower case. Arabic diacritics are removed, alef
/// variants fold together, `ة` folds to `ه`, and `ى` folds to `ي`. Parenthetical hints such
/// as `(optional)` are dropped. Punctuation, including the brackets in `checkout[email]`,
/// becomes a space.
pub fn normalize_label(input: &str) -> String {
    let stripped = strip_hints(input);
    let nfkc: String = stripped.nfkc().collect();
    let camel = split_camel(&nfkc);
    let mut raw = String::new();
    for c in camel.to_lowercase().chars() {
        if is_tashkeel(c) {
            continue;
        }
        let c = fold_arabic(c);
        if c.is_whitespace() {
            raw.push(' ');
        } else if c.is_alphanumeric() {
            raw.push(c);
        } else if matches!(
            c,
            '-' | '_' | '/' | '\\' | '.' | ',' | ':' | ';' | '|' | '[' | ']' | '{' | '}'
        ) {
            raw.push(' ');
        }
    }
    raw.split_whitespace().collect::<Vec<_>>().join(" ")
}

/// True when `phrase` appears in `text` as whole words, and is not the entire text.
pub fn contains_phrase(text: &str, phrase: &str) -> bool {
    if phrase.is_empty() || text == phrase {
        return false;
    }
    let text_words: Vec<&str> = text.split(' ').filter(|w| !w.is_empty()).collect();
    let phrase_words: Vec<&str> = phrase.split(' ').filter(|w| !w.is_empty()).collect();
    if phrase_words.is_empty() || phrase_words.len() > text_words.len() {
        return false;
    }
    text_words
        .windows(phrase_words.len())
        .any(|window| window == phrase_words.as_slice())
}

fn strip_hints(input: &str) -> String {
    let mut out = String::new();
    let mut depth = 0i32;
    for c in input.chars() {
        match c {
            '(' | '（' => depth += 1,
            ')' | '）' if depth > 0 => depth -= 1,
            '*' | '＊' if depth == 0 => {}
            c if depth == 0 => out.push(c),
            _ => {}
        }
    }
    out
}

fn split_camel(input: &str) -> String {
    let chars: Vec<char> = input.chars().collect();
    let mut out = String::new();
    for (i, c) in chars.iter().copied().enumerate() {
        if i > 0 && c.is_uppercase() {
            let prev = chars[i - 1];
            if prev.is_lowercase() || prev.is_ascii_digit() {
                out.push(' ');
            }
        }
        out.push(c);
    }
    out
}

fn is_tashkeel(c: char) -> bool {
    matches!(c, '\u{064B}'..='\u{065F}' | '\u{0670}' | '\u{0640}')
}

fn fold_arabic(c: char) -> char {
    match c {
        '\u{0622}' | '\u{0623}' | '\u{0625}' | '\u{0671}' => '\u{0627}',
        '\u{0649}' => '\u{064A}',
        '\u{0629}' => '\u{0647}',
        other => other,
    }
}
