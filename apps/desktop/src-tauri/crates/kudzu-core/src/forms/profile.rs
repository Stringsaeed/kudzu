//! Profile records: the values a form can be filled from, and how two Macs merge them.

use std::collections::{BTreeMap, HashSet};

use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use uuid::Uuid;

use crate::types::iso8601;

/// Which autocomplete section a profile is willing to fill.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize, Default)]
#[serde(rename_all = "camelCase")]
pub enum ProfileSection {
    /// Every matched control, whatever section the page named.
    #[default]
    Any,
    /// `shipping` controls, plus controls that name no section.
    Shipping,
    /// `billing` controls, plus controls that name no section.
    Billing,
}

fn section_is_any(section: &ProfileSection) -> bool {
    *section == ProfileSection::Any
}

/// A label the user added, for a control that is not one of the standard tokens.
#[derive(Debug, Clone, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct CustomField {
    pub name: String,
    pub value: String,
}

/// One reusable set of form values. Personal, Work and Shipping are names, not types.
#[derive(Debug, Clone, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct FormProfile {
    pub id: Uuid,
    pub name: String,
    #[serde(default, skip_serializing_if = "section_is_any")]
    pub section: ProfileSection,
    /// Standard autocomplete token to value. Unknown keys are kept so a newer Kudzu can
    /// round-trip a token this build does not fill yet.
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    pub fields: BTreeMap<String, String>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub custom: Vec<CustomField>,
    #[serde(with = "iso8601")]
    pub created_at: DateTime<Utc>,
    #[serde(with = "iso8601")]
    pub updated_at: DateTime<Utc>,
}

impl FormProfile {
    /// An empty profile named `name`, stamped now.
    pub fn new(name: impl Into<String>) -> Self {
        let now = Utc::now();
        Self {
            id: Uuid::new_v4(),
            name: name.into(),
            section: ProfileSection::Any,
            fields: BTreeMap::new(),
            custom: Vec::new(),
            created_at: now,
            updated_at: now,
        }
    }

    /// Sets one standard field. Empty values are stored; [`prepare_profiles`] drops them.
    pub fn with_field(mut self, token: &str, value: impl Into<String>) -> Self {
        self.fields.insert(token.to_string(), value.into());
        self
    }

    /// Sets the section this profile fills.
    pub fn with_section(mut self, section: ProfileSection) -> Self {
        self.section = section;
        self
    }
}

/// Checks and trims `incoming`, and bumps `updated_at` only when the body changed.
pub fn prepare_profiles(
    existing: &[FormProfile],
    incoming: Vec<FormProfile>,
    now: DateTime<Utc>,
) -> Result<Vec<FormProfile>, String> {
    let mut seen = HashSet::new();
    let mut out = Vec::with_capacity(incoming.len());
    for mut profile in incoming {
        let name = profile.name.trim().to_string();
        if name.is_empty() {
            return Err("Give the profile a name.".into());
        }
        if !seen.insert(profile.id) {
            return Err("Each profile needs its own id.".into());
        }
        profile.name = name;
        profile.fields = profile
            .fields
            .into_iter()
            .filter_map(|(key, value)| {
                let key = key.trim().to_string();
                let value = value.trim().to_string();
                (!key.is_empty() && !value.is_empty()).then_some((key, value))
            })
            .collect();
        profile.custom = profile
            .custom
            .into_iter()
            .filter_map(|field| {
                let name = field.name.trim().to_string();
                let value = field.value.trim().to_string();
                (!name.is_empty() && !value.is_empty()).then_some(CustomField { name, value })
            })
            .collect();
        match existing.iter().find(|saved| saved.id == profile.id) {
            Some(saved) if same_body(saved, &profile) => {
                profile.created_at = saved.created_at;
                profile.updated_at = saved.updated_at;
            }
            Some(saved) => {
                profile.created_at = saved.created_at;
                profile.updated_at = now;
            }
            None => {
                profile.created_at = now;
                profile.updated_at = now;
            }
        }
        out.push(profile);
    }
    Ok(out)
}

fn same_body(saved: &FormProfile, incoming: &FormProfile) -> bool {
    saved.name == incoming.name
        && saved.section == incoming.section
        && saved.fields == incoming.fields
        && saved.custom == incoming.custom
}

/// Profiles stored under the `profiles` key of a meta payload.
///
/// An empty string is an empty list (this Mac has not seen the record yet). Invalid JSON, or a
/// `profiles` value that is not a list of profiles, is `None`: the caller leaves local profiles
/// alone rather than wiping them.
pub fn profiles_from_payload(payload: &str) -> Option<Vec<FormProfile>> {
    if payload.is_empty() {
        return Some(Vec::new());
    }
    let value: Value = serde_json::from_str(payload).ok()?;
    match value.get("profiles") {
        None | Some(Value::Null) => Some(Vec::new()),
        Some(other) => serde_json::from_value(other.clone()).ok(),
    }
}

/// Three-way merge of profiles by id.
///
/// `base` is the last payload this Mac and the server agreed on. A side that still matches
/// `base` loses to the side that changed. When both changed, the later `updated_at` wins, and
/// a deletion loses to an edit that is newer than `base`.
pub fn merge_profiles(
    local: &[FormProfile],
    remote: &[FormProfile],
    base: &[FormProfile],
) -> Vec<FormProfile> {
    let mut seen = HashSet::new();
    let mut out = Vec::new();
    let ids = local
        .iter()
        .map(|p| p.id)
        .chain(remote.iter().map(|p| p.id))
        .chain(base.iter().map(|p| p.id));
    for id in ids {
        if !seen.insert(id) {
            continue;
        }
        let local = local.iter().find(|p| p.id == id);
        let remote = remote.iter().find(|p| p.id == id);
        let base = base.iter().find(|p| p.id == id);
        let chosen = if local == remote {
            local.cloned()
        } else if local == base {
            remote.cloned()
        } else if remote == base {
            local.cloned()
        } else {
            match (local, remote, base) {
                (Some(local), Some(remote), _) => Some(if local.updated_at >= remote.updated_at {
                    local.clone()
                } else {
                    remote.clone()
                }),
                (Some(local), None, Some(base)) => {
                    (local.updated_at > base.updated_at).then(|| local.clone())
                }
                (None, Some(remote), Some(base)) => {
                    (remote.updated_at > base.updated_at).then(|| remote.clone())
                }
                (Some(local), None, None) => Some(local.clone()),
                (None, Some(remote), None) => Some(remote.clone()),
                (None, None, _) => None,
            }
        };
        if let Some(profile) = chosen {
            out.push(profile);
        }
    }
    out
}

/// The phase 1 file the Chrome extension imports.
///
/// The `note` and `phase` fields tell the extension this is an export, not a live feed.
pub fn export_profiles(profiles: &[FormProfile], now: DateTime<Utc>) -> String {
    let value = serde_json::json!({
        "kudzu": "form-profiles",
        "version": 1,
        "phase": 1,
        "note": "Exported from Kudzu for the browser extension on this Mac. Import it in the extension. It does not update on its own.",
        "exportedAt": iso8601::format(&now),
        "profiles": profiles,
    });
    serde_json::to_string_pretty(&value).unwrap_or_else(|_| "{}".into())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::interchange::coordinator;
    use crate::interchange::dedupe;
    use crate::types::{GroupRecord, KudzuLibrary};
    use chrono::TimeZone;
    use std::collections::HashMap;

    fn at(minutes: i64) -> DateTime<Utc> {
        Utc.timestamp_opt(1_780_000_000 + minutes * 60, 0).unwrap()
    }

    fn profile(n: u64, name: &str, email: &str, minutes: i64) -> FormProfile {
        let mut profile = FormProfile::new(name).with_field("email", email);
        profile.id = Uuid::parse_str(&format!("00000000-0000-0000-0000-{n:012}")).unwrap();
        profile.created_at = at(0);
        profile.updated_at = at(minutes);
        profile
    }

    #[test]
    fn prepare_trims_drops_empty_values_and_bumps_the_stamp_only_when_the_body_changes() {
        let saved = profile(1, "Personal", "a@b.co", 0);
        let mut same = saved.clone();
        same.updated_at = at(50);
        same.fields.insert("tel".into(), "  ".into());
        let prepared = prepare_profiles(std::slice::from_ref(&saved), vec![same], at(50)).unwrap();
        assert_eq!(prepared[0].updated_at, saved.updated_at);
        assert!(!prepared[0].fields.contains_key("tel"));

        let mut renamed = saved.clone();
        renamed.name = " Work ".into();
        let prepared =
            prepare_profiles(std::slice::from_ref(&saved), vec![renamed], at(50)).unwrap();
        assert_eq!(prepared[0].name, "Work");
        assert_eq!(prepared[0].created_at, saved.created_at);
        assert_eq!(prepared[0].updated_at, at(50));
    }

    #[test]
    fn prepare_rejects_a_blank_name_and_a_repeated_id() {
        let mut blank = profile(1, "Personal", "a@b.co", 0);
        blank.name = "  ".into();
        assert!(prepare_profiles(&[], vec![blank], at(1)).is_err());
        let one = profile(1, "Personal", "a@b.co", 0);
        let two = profile(1, "Work", "c@d.co", 0);
        assert!(prepare_profiles(&[], vec![one, two], at(1)).is_err());
    }

    #[test]
    fn library_json_without_profiles_decodes_and_empty_profiles_are_omitted() {
        let json = r#"{"formatVersion":1,"groups":[],"snippets":[],"usage":[]}"#;
        let library: KudzuLibrary = serde_json::from_str(json).unwrap();
        assert!(library.profiles.is_empty());
        let encoded = serde_json::to_value(&library).unwrap();
        assert!(encoded.get("profiles").is_none());

        let mut library = library;
        library.profiles = vec![profile(1, "Personal", "a@b.co", 0)];
        let encoded = serde_json::to_string(&library).unwrap();
        let decoded: KudzuLibrary = serde_json::from_str(&encoded).unwrap();
        assert_eq!(
            decoded.profiles[0].fields.get("email").map(String::as_str),
            Some("a@b.co")
        );
    }

    #[test]
    fn export_is_marked_as_a_phase_1_file() {
        let profiles = vec![profile(1, "Personal", "a@b.co", 0)];
        let raw = export_profiles(&profiles, at(3));
        let value: Value = serde_json::from_str(&raw).unwrap();
        assert_eq!(value["kudzu"], "form-profiles");
        assert_eq!(value["phase"], 1);
        assert_eq!(value["profiles"][0]["fields"]["email"], "a@b.co");
        assert!(value["note"].as_str().unwrap().contains("does not update"));
    }

    #[test]
    fn merge_keeps_each_sides_newer_profile_and_a_real_deletion() {
        let base = vec![
            profile(1, "Personal", "old@b.co", 0),
            profile(2, "Work", "work@b.co", 0),
        ];
        let mut local_personal = profile(1, "Personal", "mine@b.co", 10);
        local_personal.updated_at = at(10);
        let local = vec![local_personal, profile(2, "Work", "work@b.co", 0)];
        let mut remote_work = profile(2, "Work", "remote@b.co", 4);
        remote_work.updated_at = at(4);
        let remote = vec![profile(1, "Personal", "old@b.co", 0), remote_work];
        let merged = merge_profiles(&local, &remote, &base);
        assert_eq!(merged[0].fields["email"], "mine@b.co");
        assert_eq!(merged[1].fields["email"], "remote@b.co");

        // Local deleted Work and did not edit it. Remote still has the base copy.
        let local = vec![profile(1, "Personal", "old@b.co", 0)];
        let remote = base.clone();
        let merged = merge_profiles(&local, &remote, &base);
        assert_eq!(merged.len(), 1);
        assert_eq!(merged[0].name, "Personal");
    }

    #[test]
    fn a_newer_edit_beats_a_delete_and_an_unsent_add_survives_an_empty_remote() {
        let base = vec![profile(1, "Personal", "old@b.co", 0)];
        let mut edited = profile(1, "Personal", "fresh@b.co", 8);
        edited.updated_at = at(8);
        let merged = merge_profiles(&[], &[edited.clone()], &base);
        assert_eq!(merged[0].fields["email"], "fresh@b.co");

        let stale = profile(1, "Personal", "old@b.co", 0);
        let merged = merge_profiles(&[], &[stale], &base);
        assert!(
            merged.is_empty(),
            "a delete wins against the unchanged base"
        );

        let added = profile(3, "Shipping", "ship@b.co", 1);
        let merged = merge_profiles(std::slice::from_ref(&added), &[], &[]);
        assert_eq!(merged, vec![added]);
    }

    #[test]
    fn dedupe_and_import_keep_profiles() {
        let mut library = KudzuLibrary {
            groups: vec![GroupRecord::new("Work"), GroupRecord::new("work")],
            profiles: vec![profile(1, "Personal", "a@b.co", 0)],
            ..KudzuLibrary::default()
        };
        let (deduped, report) = dedupe::dedupe(&library, &HashMap::new());
        assert!(report.merged_groups >= 1);
        assert_eq!(deduped.profiles, library.profiles);

        let incoming = KudzuLibrary {
            profiles: vec![
                profile(1, "Personal", "newer@b.co", 5),
                profile(4, "Shipping", "s@b.co", 1),
            ],
            ..KudzuLibrary::default()
        };
        library.groups.clear();
        let (merged, _) = coordinator::merge_library(&library, &incoming);
        assert_eq!(merged.profiles.len(), 2);
        assert_eq!(
            merged
                .profiles
                .iter()
                .find(|p| p.name == "Personal")
                .unwrap()
                .fields["email"],
            "newer@b.co"
        );
    }
}
