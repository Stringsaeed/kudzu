//! Saved form profiles and the matcher that fills a web form from one of them.
//!
//! Profiles live on the library and sync inside the iCloud meta record. The matcher is pure:
//! a scanned control in, a fill or a skip out. The browser extension ports these rules. This
//! module is the spec.

mod countries;
mod fill;
mod labels;
mod normalize;
mod profile;

pub use fill::{
    match_field, FieldFill, FieldOption, MatchOutcome, MatchVia, ScannedField, SkipReason,
};
pub use profile::{
    export_profiles, merge_profiles, prepare_profiles, profiles_from_payload, CustomField,
    FormProfile, ProfileSection,
};
