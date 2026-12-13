//! Country names and ISO codes, so a stored `EG` can select an option labelled Egypt or مصر.
//!
//! Option text that already equals the stored value matches without this table. The table is
//! only the code-to-name step.

use super::normalize::normalize_label;

struct Country {
    code: &'static str,
    name: &'static str,
    aliases: &'static [&'static str],
}

/// ISO 3166-1 alpha-2 codes Kudzu treats as the same country as their English name.
/// Aliases cover a short set of Arabic names and a few everyday spellings (`UK`, `USA`).
const COUNTRIES: &[Country] = &[
    Country {
        code: "eg",
        name: "Egypt",
        aliases: &["مصر"],
    },
    Country {
        code: "sa",
        name: "Saudi Arabia",
        aliases: &["السعودية"],
    },
    Country {
        code: "ae",
        name: "United Arab Emirates",
        aliases: &["الإمارات", "الامارات"],
    },
    Country {
        code: "kw",
        name: "Kuwait",
        aliases: &["الكويت"],
    },
    Country {
        code: "qa",
        name: "Qatar",
        aliases: &["قطر"],
    },
    Country {
        code: "jo",
        name: "Jordan",
        aliases: &["الأردن", "الاردن"],
    },
    Country {
        code: "lb",
        name: "Lebanon",
        aliases: &["لبنان"],
    },
    Country {
        code: "ma",
        name: "Morocco",
        aliases: &["المغرب"],
    },
    Country {
        code: "bh",
        name: "Bahrain",
        aliases: &["البحرين"],
    },
    Country {
        code: "om",
        name: "Oman",
        aliases: &["عمان"],
    },
    Country {
        code: "tn",
        name: "Tunisia",
        aliases: &["تونس"],
    },
    Country {
        code: "dz",
        name: "Algeria",
        aliases: &["الجزائر"],
    },
    Country {
        code: "ly",
        name: "Libya",
        aliases: &["ليبيا"],
    },
    Country {
        code: "sd",
        name: "Sudan",
        aliases: &["السودان"],
    },
    Country {
        code: "iq",
        name: "Iraq",
        aliases: &["العراق"],
    },
    Country {
        code: "us",
        name: "United States",
        aliases: &["usa", "america", "united states of america"],
    },
    Country {
        code: "gb",
        name: "United Kingdom",
        aliases: &["uk", "britain", "great britain"],
    },
    Country {
        code: "ca",
        name: "Canada",
        aliases: &[],
    },
    Country {
        code: "au",
        name: "Australia",
        aliases: &[],
    },
    Country {
        code: "nz",
        name: "New Zealand",
        aliases: &[],
    },
    Country {
        code: "ie",
        name: "Ireland",
        aliases: &[],
    },
    Country {
        code: "de",
        name: "Germany",
        aliases: &[],
    },
    Country {
        code: "fr",
        name: "France",
        aliases: &[],
    },
    Country {
        code: "it",
        name: "Italy",
        aliases: &[],
    },
    Country {
        code: "es",
        name: "Spain",
        aliases: &[],
    },
    Country {
        code: "pt",
        name: "Portugal",
        aliases: &[],
    },
    Country {
        code: "nl",
        name: "Netherlands",
        aliases: &[],
    },
    Country {
        code: "be",
        name: "Belgium",
        aliases: &[],
    },
    Country {
        code: "ch",
        name: "Switzerland",
        aliases: &[],
    },
    Country {
        code: "at",
        name: "Austria",
        aliases: &[],
    },
    Country {
        code: "se",
        name: "Sweden",
        aliases: &[],
    },
    Country {
        code: "no",
        name: "Norway",
        aliases: &[],
    },
    Country {
        code: "dk",
        name: "Denmark",
        aliases: &[],
    },
    Country {
        code: "fi",
        name: "Finland",
        aliases: &[],
    },
    Country {
        code: "pl",
        name: "Poland",
        aliases: &[],
    },
    Country {
        code: "gr",
        name: "Greece",
        aliases: &[],
    },
    Country {
        code: "tr",
        name: "Turkey",
        aliases: &["Türkiye"],
    },
    Country {
        code: "in",
        name: "India",
        aliases: &[],
    },
    Country {
        code: "pk",
        name: "Pakistan",
        aliases: &[],
    },
    Country {
        code: "cn",
        name: "China",
        aliases: &[],
    },
    Country {
        code: "jp",
        name: "Japan",
        aliases: &[],
    },
    Country {
        code: "kr",
        name: "South Korea",
        aliases: &[],
    },
    Country {
        code: "sg",
        name: "Singapore",
        aliases: &[],
    },
    Country {
        code: "my",
        name: "Malaysia",
        aliases: &[],
    },
    Country {
        code: "id",
        name: "Indonesia",
        aliases: &[],
    },
    Country {
        code: "th",
        name: "Thailand",
        aliases: &[],
    },
    Country {
        code: "ph",
        name: "Philippines",
        aliases: &[],
    },
    Country {
        code: "br",
        name: "Brazil",
        aliases: &[],
    },
    Country {
        code: "mx",
        name: "Mexico",
        aliases: &[],
    },
    Country {
        code: "ar",
        name: "Argentina",
        aliases: &[],
    },
    Country {
        code: "za",
        name: "South Africa",
        aliases: &[],
    },
    Country {
        code: "ng",
        name: "Nigeria",
        aliases: &[],
    },
    Country {
        code: "ke",
        name: "Kenya",
        aliases: &[],
    },
];

/// The alpha-2 code when `text` is that code, the English name, or a known alias.
pub fn country_code(text: &str) -> Option<&'static str> {
    let normalized = normalize_label(text);
    if normalized.is_empty() {
        return None;
    }
    COUNTRIES.iter().find_map(|country| {
        let name = normalize_label(country.name);
        let alias = country
            .aliases
            .iter()
            .any(|alias| normalize_label(alias) == normalized);
        (country.code == normalized || name == normalized || alias).then_some(country.code)
    })
}
