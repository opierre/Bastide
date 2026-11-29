"""Tests for the hand-built TLS context outgoing clients use."""

import ssl

from app.core.tls import tls_context


def test_the_context_still_verifies_certificates() -> None:
    context = tls_context()

    assert context.verify_mode == ssl.CERT_REQUIRED
    assert context.check_hostname
    assert context.cert_store_stats()["x509_ca"] > 0
