//! The benchmark routes on port 18098, on a current-thread tokio runtime.
//! GET /plaintext answers `Hello, World!`. GET /headers reads the user
//! agent, the languages and the session cookie and answers their sizes.
use bytes::Bytes;
use http_body_util::Full;
use hyper::{Request, Response, body::Incoming, header, server::conn::http1, service::service_fn};
use hyper_util::rt::TokioIo;
use std::convert::Infallible;
use tokio::net::TcpListener;

fn header<'a>(r: &'a Request<Incoming>, name: header::HeaderName) -> Option<&'a str> {
    r.headers().get(name).and_then(|v| v.to_str().ok())
}

fn cookie<'a>(r: &'a Request<Incoming>, name: &str) -> Option<&'a str> {
    header(r, header::COOKIE)?.split(';').find_map(|pair| {
        let (key, value) = pair.split_once('=')?;
        (key.trim() == name).then(|| value.trim())
    })
}

fn text(body: Bytes) -> Response<Full<Bytes>> {
    Response::builder()
        .header(header::CONTENT_TYPE, "text/plain")
        .body(Full::new(body))
        .unwrap()
}

async fn handle(r: Request<Incoming>) -> Result<Response<Full<Bytes>>, Infallible> {
    Ok(match r.uri().path() {
        "/plaintext" => text(Bytes::from_static(b"Hello, World!")),
        "/headers" => {
            let agent = header(&r, header::USER_AGENT).unwrap_or("").len();
            let languages = header(&r, header::ACCEPT_LANGUAGE).map_or(0, |l| l.split(',').count());
            let session = cookie(&r, "session").map_or(0, str::len);
            text(Bytes::from(format!("{agent} {languages} {session}")))
        }
        _ => Response::builder().status(404).body(Full::default()).unwrap(),
    })
}

fn main() {
    let rt = tokio::runtime::Builder::new_current_thread().enable_all().build().unwrap();
    rt.block_on(async {
        let listener = TcpListener::bind("127.0.0.1:18098").await.unwrap();
        println!("ready hyper");
        loop {
            let (stream, _) = listener.accept().await.unwrap();
            stream.set_nodelay(true).unwrap();
            tokio::spawn(async move {
                let _ = http1::Builder::new().serve_connection(TokioIo::new(stream), service_fn(handle)).await;
            });
        }
    });
}
