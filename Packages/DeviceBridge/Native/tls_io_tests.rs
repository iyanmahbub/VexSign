
#[cfg(test)]
mod vexsign_tls_io_tests {
    use super::*;
    use std::io;

    #[derive(Default)]
    struct Socket {
        sent: Vec<u8>,
        first: Option<usize>,
        short: Option<usize>,
        stalled: bool,
    }

    impl AsyncWrite for Socket {
        fn poll_write(mut self: Pin<&mut Self>, cx: &mut Context<'_>, data: &[u8]) -> Poll<io::Result<usize>> {
            if self.stalled {
                self.stalled = false;
                cx.waker().wake_by_ref();
                return Poll::Pending;
            }
            let n = self.first.take().or(self.short).unwrap_or(data.len()).min(data.len());
            self.sent.extend_from_slice(&data[..n]);
            Poll::Ready(Ok(n))
        }

        fn poll_flush(self: Pin<&mut Self>, _: &mut Context<'_>) -> Poll<io::Result<()>> {
            Poll::Ready(Ok(()))
        }

        fn poll_shutdown(self: Pin<&mut Self>, _: &mut Context<'_>) -> Poll<io::Result<()>> {
            Poll::Ready(Ok(()))
        }
    }

    impl AsyncRead for Socket {
        fn poll_read(self: Pin<&mut Self>, _: &mut Context<'_>, _: &mut ReadBuf<'_>) -> Poll<io::Result<()>> {
            Poll::Ready(Ok(()))
        }
    }

    fn stream(inner: Socket) -> TlsPskStream<Socket> {
        TlsPskStream {
            inner,
            keys: KeyBlock {
                client_mac_key: vec![0; 20], server_mac_key: vec![0; 20],
                client_write_key: vec![0; 16], server_write_key: vec![0; 16],
                suite: CipherSuite::Aes128CbcSha,
            },
            read_seq: 0, write_seq: 0, read_buf: Vec::new(),
            pending_record: Vec::new(), pending_record_total: 0, write_buf: Vec::new(),
        }
    }

    #[tokio::test]
    async fn partial_and_pending_writes_deliver_one_record_before_next_read() {
        for socket in [Socket { stalled: true, ..Socket::default() },
                       Socket { first: Some(2), short: Some(5), ..Socket::default() }] {
            let mut tls = stream(socket);
            let data = b"one outbound packet";
            tls.write_all(data).await.unwrap();
            assert_eq!(tls.write_seq, 1);
            // No explicit flush between writing and awaiting the peer's response.
            assert_eq!(tls.read(&mut [0u8; 1]).await.unwrap(), 0);
            let record = &tls.inner.sent;
            assert_eq!(record.len(), 5 + u16::from_be_bytes([record[3], record[4]]) as usize);
            assert_eq!(decrypt_record(&tls.keys, false, 0, CT_APPLICATION_DATA, &record[5..]).unwrap(), data);
        }
    }

    #[tokio::test]
    async fn zero_progress_during_flush_is_an_error() {
        let mut tls = stream(Socket { first: Some(1), short: Some(0), ..Socket::default() });
        tls.write_all(b"packet").await.unwrap();
        assert_eq!(tls.flush().await.unwrap_err().kind(), io::ErrorKind::WriteZero);
    }
}
