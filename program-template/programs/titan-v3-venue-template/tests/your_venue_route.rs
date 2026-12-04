//! Your venue's swap-route test — the same end-to-end suite the example passes,
//! run against `YourVenue`. Red once you've implemented YourVenue and pointed the
//! config below at a real pool + program (with SOLANA_RPC_URL set and the route
//! program built); SKIPs cleanly until then.

mod common;

use common::{RouteConfig, run_swap_route};
use solana_pubkey::Pubkey;
use titan_integration_template::your_venue::Deriverse;

fn pool() -> Pubkey {
    Pubkey::from_str_const("3vzgUvXqpqdKH55R4xVcAbThoXt5xusVLojquA3s1YHh")
}

fn venue_programs() -> Vec<Pubkey> {
    vec![Pubkey::from_str_const(
        "DRVSpZ2YUYYKgZP8XtLhAGtT1zYSCKzeHfb4DgRnrgqD",
    )]
}

#[tokio::test]
async fn swap_route_both_directions() {
    run_swap_route::<Deriverse>(RouteConfig {
        pool: pool(),
        venue_programs: venue_programs(),
    })
    .await;
}
