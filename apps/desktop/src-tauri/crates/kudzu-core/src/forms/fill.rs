//! Match one scanned control against one profile.
//!
//! Scores are part of the contract the extension copies: autocomplete 98, label 90,
//! aria-label 88, name 86, id 84, placeholder 80, input type 78, a phrase inside a longer
//! label 74. Below 74 the control is left alone.

use serde::{Deserialize, Serialize};

use super::countries::country_code;
use super::labels::{best_phrase, fallback_token, known_token};
use super::normalize::{contains_phrase, normalize_label};
use super::profile::{FormProfile, ProfileSection};

/// How the winning value was chosen.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum MatchVia {
    Autocomplete,
    Label,
    AriaLabel,
    Name,
    Id,
    Placeholder,
    InputType,
    Custom,
}

/// Why a control is never filled, even when a label looks familiar.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum SkipReason {
    Password,
    PaymentCard,
    /// Hidden, file, checkbox, button, date, and anything that is not a text control or a select.
    Unsupported,
}

/// One option of a `<select>`.
#[derive(Debug, Clone, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct FieldOption {
    pub value: String,
    pub label: String,
}

/// A control as the extension read it from the DOM. Empty strings mean "the page had none".
#[derive(Debug, Clone, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ScannedField {
    #[serde(default)]
    pub autocomplete: String,
    #[serde(default)]
    pub label: String,
    #[serde(default)]
    pub name: String,
    #[serde(default)]
    pub id: String,
    #[serde(default)]
    pub placeholder: String,
    #[serde(default)]
    pub aria_label: String,
    #[serde(default)]
    pub input_type: String,
    pub tag: String,
    #[serde(default)]
    pub options: Vec<FieldOption>,
}

/// A value the user can confirm and write.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct FieldFill {
    /// The autocomplete token, or `custom:<name>` for a custom field.
    pub key: String,
    /// What to assign. For a select this is the option's value, not the profile text.
    pub value: String,
    /// What to show in the preview. For a select this is the option label.
    pub preview: String,
    pub confidence: u8,
    pub via: MatchVia,
}

/// The matcher's answer for one control.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum MatchOutcome {
    Fill(FieldFill),
    Skip(SkipReason),
    /// No confident match, or a select whose options do not contain the value.
    None,
}

pub const SCORE_AUTOCOMPLETE: u8 = 98;
pub const SCORE_LABEL: u8 = 90;
pub const SCORE_ARIA: u8 = 88;
pub const SCORE_NAME: u8 = 86;
pub const SCORE_ID: u8 = 84;
pub const SCORE_PLACEHOLDER: u8 = 80;
pub const SCORE_INPUT_TYPE: u8 = 78;
pub const SCORE_CONTAINS: u8 = 74;

struct ParsedAuto {
    section: Option<String>,
    token: String,
}

/// Decides what to do with `field` using only `profile`.
pub fn match_field(field: &ScannedField, profile: &FormProfile) -> MatchOutcome {
    if let Some(reason) = skip_reason(field) {
        return MatchOutcome::Skip(reason);
    }
    if let Some(parsed) = parse_autocomplete(&field.autocomplete) {
        if !section_allows(profile.section, parsed.section.as_deref()) {
            return MatchOutcome::None;
        }
        if let Some(token) = known_token(&parsed.token) {
            return fill_token(
                profile,
                token,
                field,
                MatchVia::Autocomplete,
                SCORE_AUTOCOMPLETE,
            )
            .map(MatchOutcome::Fill)
            .unwrap_or(MatchOutcome::None);
        }
    }
    if let Some(hit) = best_signal(field) {
        let score = if hit.exact { hit.score } else { SCORE_CONTAINS };
        return fill_token(profile, hit.token, field, hit.via, score)
            .map(MatchOutcome::Fill)
            .unwrap_or(MatchOutcome::None);
    }
    if let Some(fill) = match_custom(field, profile) {
        return MatchOutcome::Fill(fill);
    }
    if let Some(token) = token_from_type(&field.input_type) {
        return fill_token(profile, token, field, MatchVia::InputType, SCORE_INPUT_TYPE)
            .map(MatchOutcome::Fill)
            .unwrap_or(MatchOutcome::None);
    }
    MatchOutcome::None
}

struct SignalHit {
    token: &'static str,
    exact: bool,
    score: u8,
    via: MatchVia,
    phrase_len: usize,
}

fn best_signal(field: &ScannedField) -> Option<SignalHit> {
    let signals = [
        (field.label.as_str(), SCORE_LABEL, MatchVia::Label),
        (field.aria_label.as_str(), SCORE_ARIA, MatchVia::AriaLabel),
        (field.name.as_str(), SCORE_NAME, MatchVia::Name),
        (field.id.as_str(), SCORE_ID, MatchVia::Id),
        (
            field.placeholder.as_str(),
            SCORE_PLACEHOLDER,
            MatchVia::Placeholder,
        ),
    ];
    let mut best: Option<SignalHit> = None;
    for (text, score, via) in signals {
        let Some(phrase) = best_phrase(text) else {
            continue;
        };
        let hit = SignalHit {
            token: phrase.token,
            exact: phrase.exact,
            score,
            via,
            phrase_len: phrase.phrase_len,
        };
        best = Some(match best {
            None => hit,
            Some(current) => prefer_signal(current, hit),
        });
    }
    best
}

fn prefer_signal(current: SignalHit, candidate: SignalHit) -> SignalHit {
    let current_score = if current.exact {
        current.score
    } else {
        SCORE_CONTAINS
    };
    let candidate_score = if candidate.exact {
        candidate.score
    } else {
        SCORE_CONTAINS
    };
    if candidate_score != current_score {
        return if candidate_score > current_score {
            candidate
        } else {
            current
        };
    }
    if candidate.phrase_len != current.phrase_len {
        return if candidate.phrase_len > current.phrase_len {
            candidate
        } else {
            current
        };
    }
    current
}

fn match_custom(field: &ScannedField, profile: &FormProfile) -> Option<FieldFill> {
    let signals = [
        (field.label.as_str(), SCORE_LABEL, MatchVia::Label),
        (field.aria_label.as_str(), SCORE_ARIA, MatchVia::AriaLabel),
        (field.name.as_str(), SCORE_NAME, MatchVia::Name),
        (field.id.as_str(), SCORE_ID, MatchVia::Id),
        (
            field.placeholder.as_str(),
            SCORE_PLACEHOLDER,
            MatchVia::Placeholder,
        ),
    ];
    let mut best: Option<(u8, usize, MatchVia, &str, String)> = None;
    for custom in &profile.custom {
        let phrase = normalize_label(&custom.name);
        let value = custom.value.trim();
        if phrase.is_empty() || value.is_empty() {
            continue;
        }
        for (text, score, via) in signals {
            let normalized = normalize_label(text);
            if normalized.is_empty() {
                continue;
            }
            let exact = normalized == phrase;
            let loose =
                !exact && phrase.chars().count() >= 4 && contains_phrase(&normalized, &phrase);
            if !exact && !loose {
                continue;
            }
            let confidence = if exact { score } else { SCORE_CONTAINS };
            let replace = match &best {
                None => true,
                Some((best_score, best_len, _, _, _)) => {
                    confidence > *best_score
                        || (confidence == *best_score && phrase.len() > *best_len)
                }
            };
            if replace {
                best = Some((
                    confidence,
                    phrase.len(),
                    via,
                    custom.name.as_str(),
                    value.to_string(),
                ));
            }
        }
    }
    let (confidence, _, via, name, stored) = best?;
    let (value, preview) = written_value(field, &stored)?;
    Some(FieldFill {
        key: format!("custom:{name}"),
        value,
        preview,
        confidence,
        via,
    })
}

fn fill_token(
    profile: &FormProfile,
    token: &str,
    field: &ScannedField,
    via: MatchVia,
    confidence: u8,
) -> Option<FieldFill> {
    if confidence < SCORE_CONTAINS {
        return None;
    }
    let joined;
    let stored = if let Some(value) = profile_value(profile, token) {
        value
    } else if token == "name" {
        joined = joined_name(profile)?;
        joined.as_str()
    } else {
        return None;
    };
    let (value, preview) = written_value(field, stored)?;
    Some(FieldFill {
        key: token.to_string(),
        value,
        preview,
        confidence,
        via,
    })
}

/// `name` with no stored value is the given name and family name written together.
fn joined_name(profile: &FormProfile) -> Option<String> {
    let parts: Vec<&str> = [
        "honorific-prefix",
        "given-name",
        "additional-name",
        "family-name",
        "honorific-suffix",
    ]
    .into_iter()
    .filter_map(|token| non_empty(profile.fields.get(token)))
    .collect();
    if parts.is_empty() {
        None
    } else {
        Some(parts.join(" "))
    }
}

fn profile_value<'a>(profile: &'a FormProfile, token: &str) -> Option<&'a str> {
    non_empty(profile.fields.get(token)).or_else(|| {
        fallback_token(token).and_then(|fallback| non_empty(profile.fields.get(fallback)))
    })
}

fn non_empty(value: Option<&String>) -> Option<&str> {
    value
        .map(String::as_str)
        .filter(|value| !value.trim().is_empty())
}

fn written_value(field: &ScannedField, stored: &str) -> Option<(String, String)> {
    if field.tag.eq_ignore_ascii_case("select") {
        let option = field
            .options
            .iter()
            .find(|option| option_matches(stored, option))?;
        let preview = if option.label.trim().is_empty() {
            option.value.clone()
        } else {
            option.label.clone()
        };
        return Some((option.value.clone(), preview));
    }
    let stored = stored.trim().to_string();
    Some((stored.clone(), stored))
}

fn option_matches(stored: &str, option: &FieldOption) -> bool {
    let wanted = normalize_label(stored);
    if wanted.is_empty() {
        return false;
    }
    if wanted == normalize_label(&option.label) || wanted == normalize_label(&option.value) {
        return true;
    }
    match country_code(stored) {
        Some(code) => {
            country_code(&option.label) == Some(code) || country_code(&option.value) == Some(code)
        }
        None => false,
    }
}

fn section_allows(profile: ProfileSection, field_section: Option<&str>) -> bool {
    matches!(
        (profile, field_section),
        (ProfileSection::Any, _)
            | (_, None)
            | (ProfileSection::Shipping, Some("shipping"))
            | (ProfileSection::Billing, Some("billing"))
    )
}

fn parse_autocomplete(raw: &str) -> Option<ParsedAuto> {
    let mut tokens: Vec<String> = raw
        .split_whitespace()
        .map(|token| token.to_ascii_lowercase())
        .filter(|token| !token.starts_with("section-"))
        .collect();
    if tokens.is_empty() {
        return None;
    }
    let mut section = None;
    if matches!(
        tokens.first().map(String::as_str),
        Some("shipping" | "billing")
    ) {
        section = Some(tokens.remove(0));
    }
    if matches!(
        tokens.first().map(String::as_str),
        Some("home" | "work" | "mobile" | "fax" | "pager")
    ) {
        tokens.remove(0);
    }
    let token = tokens.first()?.clone();
    if token == "on" || token == "off" {
        return None;
    }
    Some(ParsedAuto { section, token })
}

fn token_from_type(input_type: &str) -> Option<&'static str> {
    match input_type.to_ascii_lowercase().as_str() {
        "email" => Some("email"),
        "tel" => Some("tel"),
        "url" => Some("url"),
        _ => None,
    }
}

fn skip_reason(field: &ScannedField) -> Option<SkipReason> {
    let input_type = field.input_type.to_ascii_lowercase();
    if input_type == "password" {
        return Some(SkipReason::Password);
    }
    if matches!(
        input_type.as_str(),
        "hidden"
            | "file"
            | "checkbox"
            | "radio"
            | "submit"
            | "button"
            | "reset"
            | "image"
            | "range"
            | "color"
            | "date"
            | "datetime-local"
            | "time"
            | "week"
            | "month"
    ) {
        return Some(SkipReason::Unsupported);
    }
    let tag = field.tag.to_ascii_lowercase();
    if tag != "input" && tag != "textarea" && tag != "select" {
        return Some(SkipReason::Unsupported);
    }
    if let Some(reason) = secret_autocomplete(&field.autocomplete) {
        return Some(reason);
    }
    secret_text(field)
}

fn secret_autocomplete(raw: &str) -> Option<SkipReason> {
    for token in raw.split_whitespace() {
        let token = token.to_ascii_lowercase();
        if token.starts_with("section-") {
            continue;
        }
        if token == "current-password" || token == "new-password" || token == "one-time-code" {
            return Some(SkipReason::Password);
        }
        if token.starts_with("cc-") {
            return Some(SkipReason::PaymentCard);
        }
    }
    None
}

fn secret_text(field: &ScannedField) -> Option<SkipReason> {
    let blob = [
        field.label.as_str(),
        field.aria_label.as_str(),
        field.name.as_str(),
        field.id.as_str(),
        field.placeholder.as_str(),
    ]
    .join(" ");
    let normalized = normalize_label(&blob);
    if normalized.is_empty() {
        return None;
    }
    const PASSWORDS: &[&str] = &["password", "passcode", "passwd", "كلمة المرور", "كلمة السر"];
    const CARDS: &[&str] = &[
        "card number",
        "credit card",
        "debit card",
        "security code",
        "cvv",
        "cvc",
        "csc",
        "رقم البطاقة",
        "بطاقة الائتمان",
    ];
    if PASSWORDS
        .iter()
        .any(|phrase| phrase_in(&normalized, phrase))
    {
        return Some(SkipReason::Password);
    }
    if CARDS.iter().any(|phrase| phrase_in(&normalized, phrase)) {
        return Some(SkipReason::PaymentCard);
    }
    None
}

fn phrase_in(normalized_text: &str, phrase: &str) -> bool {
    let phrase = normalize_label(phrase);
    normalized_text == phrase || contains_phrase(normalized_text, &phrase)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::forms::{CustomField, FormProfile, ProfileSection};

    fn text(label: &str, name: &str) -> ScannedField {
        ScannedField {
            label: label.into(),
            name: name.into(),
            tag: "input".into(),
            input_type: "text".into(),
            ..Default::default()
        }
    }

    fn select(label: &str, name: &str, options: &[(&str, &str)]) -> ScannedField {
        ScannedField {
            label: label.into(),
            name: name.into(),
            tag: "select".into(),
            options: options
                .iter()
                .map(|(value, label)| FieldOption {
                    value: (*value).into(),
                    label: (*label).into(),
                })
                .collect(),
            ..Default::default()
        }
    }

    fn shopify_profile() -> FormProfile {
        FormProfile::new("Shipping")
            .with_section(ProfileSection::Shipping)
            .with_field("email", "saeed@example.com")
            .with_field("given-name", "Saeed")
            .with_field("family-name", "Hassan")
            .with_field("organization", "Kudzu")
            .with_field("address-line1", "12 Nile Street")
            .with_field("address-line2", "Apt 4")
            .with_field("address-level2", "Cairo")
            .with_field("address-level1", "Cairo")
            .with_field("postal-code", "11511")
            .with_field("country", "EG")
            .with_field("tel", "+20 100 000 0000")
    }

    fn fill(outcome: &MatchOutcome) -> FieldFill {
        match outcome {
            MatchOutcome::Fill(fill) => fill.clone(),
            other => panic!("expected a fill, got {other:?}"),
        }
    }

    #[test]
    fn shopify_checkout_fills_known_fields_from_labels_and_leaves_the_rest() {
        let profile = shopify_profile();
        let fields = [
            text("Email", "email"),
            select(
                "Country",
                "country",
                &[
                    ("EG", "Egypt"),
                    ("US", "United States"),
                    ("SA", "Saudi Arabia"),
                ],
            ),
            text("First name", "firstName"),
            text("Last name", "lastName"),
            text("Company (optional)", "company"),
            text("Address", "address1"),
            text("Apartment, suite, etc. (optional)", "address2"),
            text("City", "city"),
            select(
                "Governorate",
                "zone",
                &[("C", "Cairo"), ("G", "Giza"), ("ALX", "Alexandria")],
            ),
            text("Postal code", "postalCode"),
            text("Phone", "phone"),
            text("Order notes", "note"),
        ];
        let outcomes: Vec<MatchOutcome> = fields
            .iter()
            .map(|field| match_field(field, &profile))
            .collect();
        assert_eq!(fill(&outcomes[0]).value, "saeed@example.com");
        assert_eq!(fill(&outcomes[0]).via, MatchVia::Label);
        assert_eq!(fill(&outcomes[0]).confidence, SCORE_LABEL);
        assert_eq!(fill(&outcomes[1]).value, "EG");
        assert_eq!(fill(&outcomes[1]).preview, "Egypt");
        assert_eq!(fill(&outcomes[2]).value, "Saeed");
        assert_eq!(fill(&outcomes[2]).key, "given-name");
        assert_eq!(fill(&outcomes[3]).value, "Hassan");
        assert_eq!(fill(&outcomes[4]).value, "Kudzu");
        assert_eq!(fill(&outcomes[5]).value, "12 Nile Street");
        assert_eq!(fill(&outcomes[6]).value, "Apt 4");
        assert_eq!(fill(&outcomes[6]).key, "address-line2");
        assert_eq!(fill(&outcomes[7]).value, "Cairo");
        assert_eq!(fill(&outcomes[7]).key, "address-level2");
        assert_eq!(fill(&outcomes[8]).value, "C");
        assert_eq!(fill(&outcomes[8]).preview, "Cairo");
        assert_eq!(fill(&outcomes[8]).key, "address-level1");
        assert_eq!(fill(&outcomes[9]).value, "11511");
        assert_eq!(fill(&outcomes[10]).value, "+20 100 000 0000");
        assert_eq!(outcomes[11], MatchOutcome::None);
    }

    #[test]
    fn shopify_autocomplete_tokens_score_higher_and_honor_section() {
        let shipping = shopify_profile();
        let mut email = text("Email", "email");
        email.autocomplete = "email".into();
        email.input_type = "email".into();
        let matched = fill(&match_field(&email, &shipping));
        assert_eq!(matched.via, MatchVia::Autocomplete);
        assert_eq!(matched.confidence, SCORE_AUTOCOMPLETE);

        let mut first = text("First name", "firstName");
        first.autocomplete = "shipping given-name".into();
        assert_eq!(fill(&match_field(&first, &shipping)).value, "Saeed");

        let billing = shopify_profile().with_section(ProfileSection::Billing);
        assert_eq!(match_field(&first, &billing), MatchOutcome::None);
        // An untagged email still fills from a billing profile.
        let mut plain = text("Email", "checkout[email]");
        plain.autocomplete.clear();
        assert_eq!(
            fill(&match_field(&plain, &billing)).value,
            "saeed@example.com"
        );

        let mut mislabeled = text("Phone", "field");
        mislabeled.autocomplete = "email".into();
        assert_eq!(fill(&match_field(&mislabeled, &shipping)).key, "email");
    }

    #[test]
    fn a_select_with_no_matching_option_is_left_alone() {
        let profile = shopify_profile();
        let country = select(
            "Country",
            "country",
            &[("US", "United States"), ("SA", "Saudi Arabia")],
        );
        assert_eq!(match_field(&country, &profile), MatchOutcome::None);
    }

    #[test]
    fn arabic_labels_fill_and_a_country_code_matches_an_arabic_option() {
        let mut profile = FormProfile::new("شخصي");
        profile
            .fields
            .insert("email".into(), "saeed@example.com".into());
        profile.fields.insert("given-name".into(), "سعيد".into());
        profile.fields.insert("family-name".into(), "حسن".into());
        profile.fields.insert("organization".into(), "كودزو".into());
        profile
            .fields
            .insert("address-line1".into(), "١٢ شارع النيل".into());
        profile
            .fields
            .insert("address-line2".into(), "شقة ٤".into());
        profile
            .fields
            .insert("address-level2".into(), "القاهرة".into());
        profile
            .fields
            .insert("address-level1".into(), "القاهرة".into());
        profile.fields.insert("postal-code".into(), "11511".into());
        profile.fields.insert("country".into(), "EG".into());
        profile
            .fields
            .insert("tel".into(), "+20 100 000 0000".into());

        let fields = [
            text("البريد الإلكتروني", ""),
            text("الاسم الأول", ""),
            text("اسم العائلة", ""),
            text("الشركة", ""),
            text("العنوان", ""),
            text("الشقة", ""),
            text("المدينة", ""),
            select(
                "المحافظة",
                "",
                &[("القاهرة", "القاهرة"), ("الجيزة", "الجيزة")],
            ),
            text("الرمز البريدي", ""),
            text("الهاتف", ""),
            select("الدولة", "", &[("EG", "مصر"), ("SA", "السعودية")]),
            text("ملاحظات الطلب", ""),
        ];
        // A spelling without the hamza still matches the email phrase.
        let mut folded = text("البريد الالكتروني", "");
        folded.label = "البريد الالكتروني".into();
        assert_eq!(fill(&match_field(&folded, &profile)).key, "email");

        let outcomes: Vec<MatchOutcome> = fields
            .iter()
            .map(|field| match_field(field, &profile))
            .collect();
        assert_eq!(fill(&outcomes[0]).key, "email");
        assert_eq!(fill(&outcomes[1]).value, "سعيد");
        assert_eq!(fill(&outcomes[1]).key, "given-name");
        assert_eq!(fill(&outcomes[2]).key, "family-name");
        assert_eq!(fill(&outcomes[3]).key, "organization");
        assert_eq!(fill(&outcomes[4]).key, "address-line1");
        assert_eq!(fill(&outcomes[5]).key, "address-line2");
        assert_eq!(fill(&outcomes[6]).key, "address-level2");
        assert_eq!(fill(&outcomes[7]).value, "القاهرة");
        assert_eq!(fill(&outcomes[8]).key, "postal-code");
        assert_eq!(fill(&outcomes[9]).key, "tel");
        assert_eq!(fill(&outcomes[10]).value, "EG");
        assert_eq!(fill(&outcomes[10]).preview, "مصر");
        assert_eq!(outcomes[11], MatchOutcome::None);
    }

    #[test]
    fn password_and_card_fields_are_skipped() {
        let profile = shopify_profile();
        let mut password = text("Password", "password");
        password.input_type = "password".into();
        assert_eq!(
            match_field(&password, &profile),
            MatchOutcome::Skip(SkipReason::Password)
        );

        let mut otp = text("Code", "otp");
        otp.autocomplete = "one-time-code".into();
        assert_eq!(
            match_field(&otp, &profile),
            MatchOutcome::Skip(SkipReason::Password)
        );

        let mut card = text("Card number", "cardnumber");
        assert_eq!(
            match_field(&card, &profile),
            MatchOutcome::Skip(SkipReason::PaymentCard)
        );
        card.label.clear();
        card.autocomplete = "cc-number".into();
        assert_eq!(
            match_field(&card, &profile),
            MatchOutcome::Skip(SkipReason::PaymentCard)
        );

        let arabic = text("كلمة المرور", "secret");
        assert_eq!(
            match_field(&arabic, &profile),
            MatchOutcome::Skip(SkipReason::Password)
        );
    }

    #[test]
    fn input_type_name_placeholder_and_custom_fields_match_when_the_label_does_not() {
        let mut profile = shopify_profile();
        profile.custom.push(CustomField {
            name: "Loyalty number".into(),
            value: "K-42".into(),
        });

        let mut email = ScannedField {
            tag: "input".into(),
            input_type: "email".into(),
            ..Default::default()
        };
        assert_eq!(
            fill(&match_field(&email, &profile)).via,
            MatchVia::InputType
        );
        assert_eq!(
            fill(&match_field(&email, &profile)).confidence,
            SCORE_INPUT_TYPE
        );

        email.input_type = "text".into();
        email.name = "customerEmail".into();
        assert_eq!(fill(&match_field(&email, &profile)).via, MatchVia::Name);
        assert_eq!(
            fill(&match_field(&email, &profile)).confidence,
            SCORE_CONTAINS
        );

        email.name.clear();
        email.placeholder = "you@shop.com".into();
        assert_eq!(match_field(&email, &profile), MatchOutcome::None);

        email.placeholder = "Email address".into();
        assert_eq!(
            fill(&match_field(&email, &profile)).via,
            MatchVia::Placeholder
        );

        let loyalty = text("Loyalty number", "loyalty");
        let matched = fill(&match_field(&loyalty, &profile));
        assert_eq!(matched.value, "K-42");
        assert_eq!(matched.key, "custom:Loyalty number");
        assert_eq!(matched.via, MatchVia::Label);
    }

    #[test]
    fn autocomplete_off_falls_through_to_the_label() {
        let profile = shopify_profile();
        let mut email = text("Email", "email");
        email.autocomplete = "off".into();
        assert_eq!(fill(&match_field(&email, &profile)).via, MatchVia::Label);
    }

    #[test]
    fn an_empty_standard_value_does_not_fall_through_to_a_custom_field() {
        let mut profile = FormProfile::new("Personal");
        profile.custom.push(CustomField {
            name: "Email".into(),
            value: "custom@example.com".into(),
        });
        let email = text("Email", "email");
        assert_eq!(match_field(&email, &profile), MatchOutcome::None);
    }

    #[test]
    fn a_full_name_joins_first_and_last_when_name_is_empty() {
        let mut profile = FormProfile::new("Personal");
        profile.fields.insert("given-name".into(), "Saeed".into());
        profile.fields.insert("family-name".into(), "Hassan".into());
        let arabic = text("الاسم بالكامل", "n");
        let matched = fill(&match_field(&arabic, &profile));
        assert_eq!(matched.key, "name");
        assert_eq!(matched.value, "Saeed Hassan");

        profile.fields.insert("name".into(), "Saeed Ali Hassan".into());
        let explicit = fill(&match_field(&arabic, &profile));
        assert_eq!(explicit.value, "Saeed Ali Hassan");
    }
}
