mod lcu;
mod metatft;
mod tft_log;

pub use lcu::{detect_lcu_current_player, LocalClientPlayer};
pub use metatft::parse_previous_season;
pub use tft_log::{standalone_match_state, tft_log_left_game_since};

#[cfg(test)]
#[allow(unused_imports)]
use tft_log::parse_tbd_payload_from_text;

#[derive(Debug, Clone)]
pub(super) struct DetectedPlayer {
    pub(super) 
game_name: String,
    pub(super) tag_line: String,
    pub(super) is_self: bool,
}

/// Detect the current lobby players from local sources (`TFT.log`, LCU, Live Client API).
/// Prefers the first source with a full 8-player lobby, otherwise keeps the largest list found.
async fn detect_lobby_players_raw(
    self_riot_id: Option<&str>,
) -> Option<(String, Vec<DetectedPlayer>, Option<String>)> {
    let self_owned = self_riot_id.map(str::to_string);
    let tft_log_res = tokio::task::spawn_blocking(move || {
        tft_log::detect_standalone_tft_log_players(self_owned.as_deref())
    })
    .await
    .ok()
    .flatten();

    let mut best: Option<(String, Vec<DetectedPlayer>, Option<String>)> =
        tft_log_res.map(|(players, plat)| ("tft_log".to_string(), players, plat));

    if best.as_ref().map(|(_, p, _)| p.len() >= 8).unwrap_or(false) {
        return best;
    }

    if let Some((players, plat)) = lcu::detect_lcu_players(self_riot_id).await {
        if best.as_ref().map(|(_, b, _)| players.len() > b.len()).unwrap_or(true) {
            best = Some(("lcu".to_string(), players, plat));
        }
        if best.as_ref().map(|(_, p, _)| p.len() >= 8).unwrap_or(false) {
            return best;
        }
    }

    if let Some((players, plat)) = lcu::detect_live_client_players(self_riot_id).await {
        if best.as_ref().map(|(_, b, _)| players.len() > b.len()).unwrap_or(true) {
            best = Some(("live_client".to_string(), players, plat));
        }
    }

    best
}

/// Lightweight helper for RoundTracker: returns `(lobby_riot_ids, detected_self_riot_id)`
/// using multi-source detection
/// (`TFT.log` -> LCU `/lol-gameflow/v1/session` -> Live Client Data API).
pub async fn detect_current_lobby_riot_ids(
    self_riot_id: Option<&str>,
) -> (Vec<String>, Option<String>) {
    let Some((_, players, _)) = detect_lobby_players_raw(self_riot_id).await else {
        return (Vec::new(), None);
    };
    let mut detected_self: Option<String> = None;
    let mut ids: Vec<String> = Vec::with_capacity(players.len());
    for p in players {
        let full = if p.tag_line.is_empty() {
            p.game_name
        } else {
            format!("{}#{}", p.game_name, p.tag_line)
        };
        if p.is_self && detected_self.is_none() {
            detected_self = Some(full.clone());
        }
        if !ids.iter().any(|x| x.eq_ignore_ascii_case(&full)) {
            ids.push(full);
        }
    }
    (ids, detected_self)
}

#[cfg(test)]
#[path = "../lobby_tests.rs"]
mod tests;
