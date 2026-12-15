//! Phrases that identify a standard autocomplete token.
//!
//! English and Arabic. The Arabic entries are stored with their usual spelling; matching
//! folds them the same way it folds the page.

use super::normalize::{contains_phrase, normalize_label};

struct Entry {
    phrase: &'static str,
    token: &'static str,
    /// When false, the phrase matches only as the whole label. "name" is one of these:
    /// inside "first name" the longer phrase has to win, and a loose "name" is too easy.
    contains: bool,
}

const ENTRIES: &[Entry] = &[
    Entry {
        phrase: "first name",
        token: "given-name",
        contains: true,
    },
    Entry {
        phrase: "given name",
        token: "given-name",
        contains: true,
    },
    Entry {
        phrase: "forename",
        token: "given-name",
        contains: true,
    },
    Entry {
        phrase: "firstname",
        token: "given-name",
        contains: false,
    },
    Entry {
        phrase: "fname",
        token: "given-name",
        contains: false,
    },
    Entry {
        phrase: "last name",
        token: "family-name",
        contains: true,
    },
    Entry {
        phrase: "family name",
        token: "family-name",
        contains: true,
    },
    Entry {
        phrase: "surname",
        token: "family-name",
        contains: true,
    },
    Entry {
        phrase: "lastname",
        token: "family-name",
        contains: false,
    },
    Entry {
        phrase: "lname",
        token: "family-name",
        contains: false,
    },
    Entry {
        phrase: "middle name",
        token: "additional-name",
        contains: true,
    },
    Entry {
        phrase: "full name",
        token: "name",
        contains: true,
    },
    Entry {
        phrase: "your name",
        token: "name",
        contains: true,
    },
    Entry {
        phrase: "customer name",
        token: "name",
        contains: true,
    },
    Entry {
        phrase: "name",
        token: "name",
        contains: false,
    },
    Entry {
        phrase: "company name",
        token: "organization",
        contains: true,
    },
    Entry {
        phrase: "business name",
        token: "organization",
        contains: true,
    },
    Entry {
        phrase: "company",
        token: "organization",
        contains: true,
    },
    Entry {
        phrase: "organization",
        token: "organization",
        contains: true,
    },
    Entry {
        phrase: "organisation",
        token: "organization",
        contains: true,
    },
    Entry {
        phrase: "job title",
        token: "organization-title",
        contains: true,
    },
    Entry {
        phrase: "email address",
        token: "email",
        contains: true,
    },
    Entry {
        phrase: "e mail",
        token: "email",
        contains: true,
    },
    Entry {
        phrase: "email",
        token: "email",
        contains: true,
    },
    Entry {
        phrase: "phone number",
        token: "tel",
        contains: true,
    },
    Entry {
        phrase: "mobile number",
        token: "tel",
        contains: true,
    },
    Entry {
        phrase: "cell phone",
        token: "tel",
        contains: true,
    },
    Entry {
        phrase: "phone",
        token: "tel",
        contains: true,
    },
    Entry {
        phrase: "mobile",
        token: "tel",
        contains: true,
    },
    Entry {
        phrase: "telephone",
        token: "tel",
        contains: true,
    },
    Entry {
        phrase: "cell",
        token: "tel",
        contains: true,
    },
    Entry {
        phrase: "tel",
        token: "tel",
        contains: false,
    },
    Entry {
        phrase: "street address",
        token: "address-line1",
        contains: true,
    },
    Entry {
        phrase: "address line 1",
        token: "address-line1",
        contains: true,
    },
    Entry {
        phrase: "address1",
        token: "address-line1",
        contains: false,
    },
    Entry {
        phrase: "address 1",
        token: "address-line1",
        contains: true,
    },
    Entry {
        phrase: "address",
        token: "address-line1",
        contains: true,
    },
    Entry {
        phrase: "street",
        token: "address-line1",
        contains: true,
    },
    Entry {
        phrase: "address line 2",
        token: "address-line2",
        contains: true,
    },
    Entry {
        phrase: "address2",
        token: "address-line2",
        contains: false,
    },
    Entry {
        phrase: "address 2",
        token: "address-line2",
        contains: true,
    },
    Entry {
        phrase: "apartment",
        token: "address-line2",
        contains: true,
    },
    Entry {
        phrase: "suite",
        token: "address-line2",
        contains: true,
    },
    Entry {
        phrase: "flat",
        token: "address-line2",
        contains: true,
    },
    Entry {
        phrase: "unit",
        token: "address-line2",
        contains: false,
    },
    Entry {
        phrase: "apt",
        token: "address-line2",
        contains: false,
    },
    Entry {
        phrase: "address line 3",
        token: "address-line3",
        contains: true,
    },
    Entry {
        phrase: "city",
        token: "address-level2",
        contains: true,
    },
    Entry {
        phrase: "town",
        token: "address-level2",
        contains: true,
    },
    Entry {
        phrase: "governorate",
        token: "address-level1",
        contains: true,
    },
    Entry {
        phrase: "province",
        token: "address-level1",
        contains: true,
    },
    Entry {
        phrase: "prefecture",
        token: "address-level1",
        contains: true,
    },
    Entry {
        phrase: "emirate",
        token: "address-level1",
        contains: true,
    },
    Entry {
        phrase: "county",
        token: "address-level1",
        contains: true,
    },
    Entry {
        phrase: "state",
        token: "address-level1",
        contains: true,
    },
    Entry {
        phrase: "region",
        token: "address-level1",
        contains: true,
    },
    Entry {
        phrase: "country region",
        token: "country",
        contains: true,
    },
    Entry {
        phrase: "country",
        token: "country",
        contains: true,
    },
    Entry {
        phrase: "postal code",
        token: "postal-code",
        contains: true,
    },
    Entry {
        phrase: "post code",
        token: "postal-code",
        contains: true,
    },
    Entry {
        phrase: "zip code",
        token: "postal-code",
        contains: true,
    },
    Entry {
        phrase: "postcode",
        token: "postal-code",
        contains: true,
    },
    Entry {
        phrase: "postalcode",
        token: "postal-code",
        contains: false,
    },
    Entry {
        phrase: "zipcode",
        token: "postal-code",
        contains: false,
    },
    Entry {
        phrase: "zip",
        token: "postal-code",
        contains: true,
    },
    Entry {
        phrase: "username",
        token: "username",
        contains: true,
    },
    Entry {
        phrase: "user name",
        token: "username",
        contains: true,
    },
    Entry {
        phrase: "website",
        token: "url",
        contains: true,
    },
    Entry {
        phrase: "web site",
        token: "url",
        contains: true,
    },
    Entry {
        phrase: "date of birth",
        token: "bday",
        contains: true,
    },
    Entry {
        phrase: "birth date",
        token: "bday",
        contains: true,
    },
    Entry {
        phrase: "birthday",
        token: "bday",
        contains: true,
    },
    Entry {
        phrase: "الاسم الاول",
        token: "given-name",
        contains: true,
    },
    Entry {
        phrase: "الاسم الأول",
        token: "given-name",
        contains: true,
    },
    Entry {
        phrase: "اسم العائلة",
        token: "family-name",
        contains: true,
    },
    Entry {
        phrase: "الاسم الاخير",
        token: "family-name",
        contains: true,
    },
    Entry {
        phrase: "الاسم الأخير",
        token: "family-name",
        contains: true,
    },
    Entry {
        phrase: "الاسم الكامل",
        token: "name",
        contains: true,
    },
    Entry {
        phrase: "الاسم بالكامل",
        token: "name",
        contains: true,
    },
    Entry {
        phrase: "اسم الشركة",
        token: "organization",
        contains: true,
    },
    Entry {
        phrase: "الشركة",
        token: "organization",
        contains: true,
    },
    Entry {
        phrase: "البريد الالكتروني",
        token: "email",
        contains: true,
    },
    Entry {
        phrase: "البريد الإلكتروني",
        token: "email",
        contains: true,
    },
    Entry {
        phrase: "الايميل",
        token: "email",
        contains: true,
    },
    Entry {
        phrase: "الإيميل",
        token: "email",
        contains: true,
    },
    Entry {
        phrase: "رقم الهاتف",
        token: "tel",
        contains: true,
    },
    Entry {
        phrase: "الهاتف",
        token: "tel",
        contains: true,
    },
    Entry {
        phrase: "الجوال",
        token: "tel",
        contains: true,
    },
    Entry {
        phrase: "الموبايل",
        token: "tel",
        contains: true,
    },
    Entry {
        phrase: "عنوان الشارع",
        token: "address-line1",
        contains: true,
    },
    Entry {
        phrase: "العنوان",
        token: "address-line1",
        contains: true,
    },
    Entry {
        phrase: "رقم الشقة",
        token: "address-line2",
        contains: true,
    },
    Entry {
        phrase: "الشقة",
        token: "address-line2",
        contains: true,
    },
    Entry {
        phrase: "الشقه",
        token: "address-line2",
        contains: true,
    },
    Entry {
        phrase: "المدينة",
        token: "address-level2",
        contains: true,
    },
    Entry {
        phrase: "المحافظة",
        token: "address-level1",
        contains: true,
    },
    Entry {
        phrase: "الولاية",
        token: "address-level1",
        contains: true,
    },
    Entry {
        phrase: "المنطقة",
        token: "address-level1",
        contains: true,
    },
    Entry {
        phrase: "الدولة",
        token: "country",
        contains: true,
    },
    Entry {
        phrase: "البلد",
        token: "country",
        contains: true,
    },
    Entry {
        phrase: "الرمز البريدي",
        token: "postal-code",
        contains: true,
    },
    Entry {
        phrase: "الرمز البريدى",
        token: "postal-code",
        contains: true,
    },
];

pub struct PhraseHit {
    pub token: &'static str,
    pub exact: bool,
    pub phrase_len: usize,
}

/// The best dictionary phrase in `text`, preferring an exact match and then a longer phrase.
pub fn best_phrase(text: &str) -> Option<PhraseHit> {
    let normalized = normalize_label(text);
    if normalized.is_empty() {
        return None;
    }
    let mut best: Option<PhraseHit> = None;
    for entry in ENTRIES {
        let phrase = normalize_label(entry.phrase);
        if phrase.is_empty() {
            continue;
        }
        let exact = normalized == phrase;
        let loose = !exact && entry.contains && contains_phrase(&normalized, &phrase);
        if !exact && !loose {
            continue;
        }
        let hit = PhraseHit {
            token: entry.token,
            exact,
            phrase_len: phrase.len(),
        };
        best = Some(match best {
            None => hit,
            Some(current) => prefer(current, hit),
        });
    }
    best
}

fn prefer(current: PhraseHit, candidate: PhraseHit) -> PhraseHit {
    match (candidate.exact, current.exact) {
        (true, false) => return candidate,
        (false, true) => return current,
        _ => {}
    }
    if candidate.phrase_len > current.phrase_len {
        candidate
    } else {
        current
    }
}

/// HTML autocomplete tokens phase 1 understands. Card and password tokens are not here.
pub const FIELD_TOKENS: &[&str] = &[
    "name",
    "honorific-prefix",
    "given-name",
    "additional-name",
    "family-name",
    "honorific-suffix",
    "nickname",
    "username",
    "email",
    "organization",
    "organization-title",
    "street-address",
    "address-line1",
    "address-line2",
    "address-line3",
    "address-level4",
    "address-level3",
    "address-level2",
    "address-level1",
    "country",
    "country-name",
    "postal-code",
    "tel",
    "tel-country-code",
    "tel-national",
    "tel-area-code",
    "tel-local",
    "tel-extension",
    "url",
    "bday",
    "bday-day",
    "bday-month",
    "bday-year",
    "sex",
    "language",
    "impp",
];

pub fn known_token(token: &str) -> Option<&'static str> {
    FIELD_TOKENS
        .iter()
        .copied()
        .find(|candidate| *candidate == token)
}

/// A more specific token uses this value when its own slot is empty.
pub fn fallback_token(token: &str) -> Option<&'static str> {
    match token {
        "country-name" => Some("country"),
        "street-address" => Some("address-line1"),
        "tel-national" | "tel-local" => Some("tel"),
        _ => None,
    }
}
