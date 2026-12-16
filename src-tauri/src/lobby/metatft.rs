/// Extract previous season rank from MetaTFT's `rating_history` object.
/// Keys look like `"TFTSet18"`, `"TFTSet17"`, `"TFTSet9_2"`.
/// Returns `(set_label, end_rank, peak_rank)` e.g. `("Set 18", "GRANDMASTER I 581 LP", "CHALLENGER I 1852 LP")`.
pub fn parse_previous_season(root: &serde_json::Value) -> (String, String, String) {
    let Some(rh) = root.get("rating_history").and_then(|v| v.as_object()) else {
        return (String::new(), String::new(), String::new());
    };

    let current_set = root
        .get("matches")
        .and_then(|v| v.as_array())
        .and_then(|arr| arr.first())
        .and_then(|m| m.get("tft_set"))
        .and_then(|v| v.as_str())
        .unwrap_or("");

    let mut best: Option<(f64, String, String, String)> = None;

    for (set_key, queues) in rh {
        if !current_set.is_empty() && set_key.eq_ignore_ascii_case(current_set) {
            continue;
        }
        // Parse numeric version from keys like "TFTSet18" or "TFTSet9_2"
        let stripped = set_key.trim_start_matches("TFTSet");
        let parts: Vec<&str> = stripped.split('_').collect();
        let major: f64 = match parts.first().and_then(|s| s.parse::<f64>().ok()) {
            Some(n) => n,
            None => continue,
        };
        let minor: f64 = parts
            .get(1)
            .and_then(|s| s.parse::<f64>().ok())
            .unwrap_or(0.0);
        let version_score = major + minor * 0.1;

        let Some(entry) = queues.get("1100").or_else(|| queues.get("1160")) else {
            continue;
        };
        let rating_text = entry
            .get("rating_text")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .trim()
            .to_string();
        let peak_rating = entry
            .get("peak_rating")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .trim()
            .to_string();

        if rating_text.is_empty() && peak_rating.is_empty() {
            continue;
        }

        let label = if minor > 0.0 {
            format!("Set {}.{}", major as i64, minor as i64)
        } else {
            format!("Set {}", major as i64)
        };

        if best.as_ref().map_or(true, |(score, _, _, _)| version_score > *score) {
            best = Some((version_score, label, rating_text, peak_rating));
        }
    }

    match best {
        Some((_, label, rating, peak)) => (label, rating, peak),
        None => (String::new(), String::new(), String::new()),
    }
}

