#!/usr/bin/env python3
"""Genera los diagramas de la Clase 8.

Lee diagramas/fuente/*.svg, reemplaza cada href="icon:NOMBRE" por el ícono
oficial de AWS (incrustado en base64, así la imagen no depende de logos-aws/)
y escribe diagramas/<nombre>.svg y diagramas/<nombre>.png.

Uso: python3 diagramas/generar.py   (necesita rsvg-convert para el PNG)
"""
import base64
import pathlib
import re
import shutil
import subprocess
import sys

AQUI = pathlib.Path(__file__).resolve().parent
LOGOS = AQUI.parent / "logos-aws"
SERV = "Architecture-Service-Icons_07312025"
RES = "Resource-Icons_07312025"
GEN = f"{RES}/Res_General-Icons/Res_48_Light"

ICONOS = {
    "cloudfront": f"{SERV}/Arch_Networking-Content-Delivery/64/Arch_Amazon-CloudFront_64.svg",
    "s3": f"{SERV}/Arch_Storage/64/Arch_Amazon-Simple-Storage-Service_64.svg",
    "cognito": f"{SERV}/Arch_Security-Identity-Compliance/64/Arch_Amazon-Cognito_64.svg",
    "apigw": f"{SERV}/Arch_Networking-Content-Delivery/64/Arch_Amazon-API-Gateway_64.svg",
    "lambda": f"{SERV}/Arch_Compute/64/Arch_AWS-Lambda_64.svg",
    "dynamodb": f"{SERV}/Arch_Database/64/Arch_Amazon-DynamoDB_64.svg",
    "cloudwatch": f"{SERV}/Arch_Management-Governance/64/Arch_Amazon-CloudWatch_64.svg",
    "sns": f"{SERV}/Arch_App-Integration/64/Arch_Amazon-Simple-Notification-Service_64.svg",
    "budgets": f"{SERV}/Arch_Cloud-Financial-Management/64/Arch_AWS-Budgets_64.svg",
    "cloudformation": f"{SERV}/Arch_Management-Governance/64/Arch_AWS-CloudFormation_64.svg",
    "logs": f"{RES}/Res_Management-Governance/Res_Amazon-CloudWatch_Logs_48.svg",
    "alarma": f"{RES}/Res_Management-Governance/Res_Amazon-CloudWatch_Alarm_48.svg",
    "tabla": f"{RES}/Res_Database/Res_Amazon-DynamoDB_Items_48.svg",
    "template": f"{RES}/Res_Management-Governance/Res_AWS-CloudFormation_Template_48.svg",
    "changeset": f"{RES}/Res_Management-Governance/Res_AWS-CloudFormation_Change-Set_48.svg",
    "rol": f"{RES}/Res_Security-Identity-Compliance/Res_AWS-Identity-Access-Management_Role_48.svg",
    "usuario": f"{GEN}/Res_User_48_Light.svg",
    "cliente": f"{GEN}/Res_Client_48_Light.svg",
    "correo": f"{GEN}/Res_Email_48_Light.svg",
    "nube": "Architecture-Group-Icons_07312025/AWS-Cloud-logo_32.svg",
}


def data_uri(nombre):
    ruta = LOGOS / ICONOS[nombre]
    return "data:image/svg+xml;base64," + base64.b64encode(ruta.read_bytes()).decode()


def main():
    rsvg = shutil.which("rsvg-convert")
    for fuente in sorted((AQUI / "fuente").glob("*.svg")):
        texto = re.sub(r'href="icon:([a-z0-9]+)"',
                       lambda m: f'href="{data_uri(m.group(1))}"',
                       fuente.read_text(encoding="utf-8"))
        svg = AQUI / fuente.name
        svg.write_text(texto, encoding="utf-8")
        if rsvg:
            subprocess.run([rsvg, str(svg), "-o", str(svg.with_suffix(".png"))], check=True)
        print("listo:", svg.name, "+ png" if rsvg else "(sin rsvg-convert: solo svg)")


if __name__ == "__main__":
    sys.exit(main())
