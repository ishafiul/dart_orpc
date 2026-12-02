//! Answers GET /plaintext with `Hello, World!` on port 18098, on a
//! current-thread tokio runtime.
use bytes::Bytes;
use http_body_util::Full;
use hyper::{Request, Response, body::Incoming, header, server::conn::http1, service::service_fn};
use hyper_util::rt::TokioIo;
use std::convert::Infallible;
use tokio::net::TcpListener;

async fn handle(r: Request<Incoming>) -> Result<Response<Full<Bytes>>, Infallible> {
    Ok(if r.uri().path() == "/plaintext" {
        Response::builder()
            .header(header::CONTENT_TYPE, "text/plain")
            .body(Full::new(Bytes::from_static(b"Hello, World!")))
            .unwrap()
    } else {
        Response::builder().status(404).body(Full::default()).unwrap()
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
