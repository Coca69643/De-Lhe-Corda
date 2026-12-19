#!/usr/bin/env python3
"""Gera o keystore público do projeto (PKCS#12).

Uso (apenas para regenerar — o .p12 já está em signing/):
    python3 scripts/make_keystore.py

A senha é pública de propósito: o mesmo certificado assina TODAS as
versões oficiais, permitindo instalar por cima (upgrade) dos APKs.
"""
import datetime
import pathlib

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.hazmat.primitives.serialization import pkcs12
from cryptography.x509.oid import NameOID

SENHA = b"pato1934"
ALIAS = "pato-on"
ARQUIVO = pathlib.Path(__file__).resolve().parent.parent / "signing" / "release.p12"

def main() -> None:
    chave = rsa.generate_private_key(public_exponent=65537, key_size=2048)

    nome = x509.Name([
        x509.NameAttribute(NameOID.COMMON_NAME, "Um Pato e um Sonho"),
        x509.NameAttribute(NameOID.ORGANIZATION_NAME, "Coca Studio"),
        x509.NameAttribute(NameOID.COUNTRY_NAME, "BR"),
    ])
    hoje = datetime.datetime.now(datetime.timezone.utc)
    cert = (
        x509.CertificateBuilder()
        .subject_name(nome)
        .issuer_name(nome)
        .public_key(chave.public_key())
        .serial_number(x509.random_serial_number())
        .not_valid_before(hoje - datetime.timedelta(days=1))
        .not_valid_after(hoje + datetime.timedelta(days=10950))  # ~30 anos
        .add_extension(x509.BasicConstraints(ca=True, path_length=None), critical=True)
        .sign(chave, hashes.SHA256())
    )

    ARQUIVO.parent.mkdir(parents=True, exist_ok=True)
    ARQUIVO.write_bytes(
        pkcs12.serialize_key_and_certificates(
            name=ALIAS.encode(),
            key=chave,
            cert=cert,
            cas=None,
            encryption_algorithm=serialization.BestAvailableEncryption(SENHA),
        )
    )
    print(f"keystore escrito em {ARQUIVO}")

if __name__ == "__main__":
    main()
