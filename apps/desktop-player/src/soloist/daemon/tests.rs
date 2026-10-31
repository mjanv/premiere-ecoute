use super::*;
use std::path::Path;

#[test]
fn launches_with_a_local_websocket_on_a_port_the_os_picks() {
    let args = args("Premiere Ecoute", "k3y", Path::new(r"C:\data"));
    let args: Vec<_> = args.iter().map(|a| a.to_str().unwrap()).collect();
    assert_eq!(
        args,
        [
            "--device-name",
            "Premiere Ecoute",
            "--api-key",
            "k3y",
            "--data-dir",
            r"C:\data",
            "--ws",
            "127.0.0.1:0"
        ]
    );
}

#[test]
fn the_endpoint_comes_from_the_two_runtime_files() {
    assert_eq!(
        endpoint("127.0.0.1\n", "51234\r\n"),
        Ok("ws://127.0.0.1:51234".into())
    );
    assert_eq!(
        endpoint("127.0.0.1:51234", "51234"),
        Ok("ws://127.0.0.1:51234".into())
    );
    assert_eq!(endpoint("::1", "51234"), Ok("ws://[::1]:51234".into()));
}

#[test]
fn an_endpoint_off_this_machine_is_refused_the_api_has_no_authentication() {
    assert!(endpoint("0.0.0.0", "51234").is_err());
    assert!(endpoint("192.168.1.10", "51234").is_err());
    assert!(endpoint("example.com", "51234").is_err());
}

#[test]
fn a_port_that_is_not_one_is_refused() {
    assert!(endpoint("127.0.0.1", "").is_err());
    assert!(endpoint("127.0.0.1", "0").is_err());
    assert!(endpoint("127.0.0.1", "70000").is_err());
}

#[test]
fn exit_code_10_is_an_expired_build_the_rest_can_be_retried() {
    assert_eq!(Exit::from_code(Some(10)), Exit::Expired);
    assert_eq!(Exit::from_code(Some(0)), Exit::Stopped(Some(0)));
    assert_eq!(Exit::from_code(Some(1)), Exit::Stopped(Some(1)));
    assert_eq!(Exit::from_code(None), Exit::Stopped(None));
}

#[test]
fn the_days_left_come_from_what_soloist_logs_at_start() {
    let log = "2026-10-31 18:57:05.164: soloist 1.3.10.31 build 1793361706 (20261030)\n\
               2026-10-31 18:57:05.165: client expires in 88 days\n\
               2026-10-31 18:57:05.262: api: websocket server listening on 127.0.0.1:51724\n";
    assert_eq!(days_left(log), Some(88));
    assert_eq!(days_left("x: client expires in 1 day\n"), Some(1));
    assert_eq!(days_left("x: client expires in 0 days\n"), Some(0));
    assert_eq!(days_left("nothing about it"), None);
    assert_eq!(days_left("x: client expires in many days"), None);
}
