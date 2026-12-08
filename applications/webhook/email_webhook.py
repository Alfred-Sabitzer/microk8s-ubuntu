import smtplib
from email.message import EmailMessage
from flask import Flask, request, jsonify
import pgpy

app = Flask(__name__)

# Konfiguration
SMTP_SERVER = "mail.deinedomain.at"
SMTP_PORT = 587
SMTP_USER = "alerts@deinedomain.at"
SMTP_PASS = "DEIN_PASSWORT"
RECIPIENT = "admin@deinedomain.at"
PUBLIC_KEY_PATH = "/etc/alertmanager/admin_pubkey.asc"

def encrypt_message(plain_text):
    # Öffentlichen Schlüssel laden und Text verschlüsseln
    pub_key, _ = pgpy.PGPKey.from_file(PUBLIC_KEY_PATH)
    pgp_msg = pgpy.PGPMessage.new(plain_text)
    encrypted_msg = pub_key.encrypt(pgp_msg)
    return str(encrypted_msg)

def send_email(subject, body):
    msg = EmailMessage()
    msg['Subject'] = subject
    msg['From'] = SMTP_USER
    msg['To'] = RECIPIENT
    msg.set_content(body)

    with smtplib.SMTP(SMTP_SERVER, SMTP_PORT) as server:
        server.starttls()
        server.login(SMTP_USER, SMTP_PASS)
        server.send_message(msg)

@app.route('/webhook/email', methods=['POST'])
def alertmanager_webhook():
    data = request.json
    status = data.get('status', 'unknown').upper()
    common_labels = data.get('commonLabels', {})
    alertname = common_labels.get('alertname', 'Alert')
    severity = common_labels.get('severity', 'info')
    
    # Ausgabeformat für E-Mail (ausführlicher Bericht)
    lines = [
        f"Status: {status}",
        f"Schweregrad: {severity}",
        f"Alert: {alertname}",
        "-" * 40
    ]
    
    for alert in data.get('alerts', []):
        lines.append(f"Instanz: {alert['labels'].get('instance', 'N/A')}")
        lines.append(f"Start:   {alert.get('startsAt', 'N/A')}")
        lines.append(f"Details: {alert['annotations'].get('description', 'Keine Details')}")
        lines.append("-" * 40)
        
    plain_body = "\n".join(lines)
    
    try:
        encrypted_body = encrypt_message(plain_body)
        subject = f"[{status}] [{severity.upper()}] {alertname}"
        send_email(subject, encrypted_body)
        return jsonify({"status": "encrypted and sent"}), 200
    except Exception as e:
        return jsonify({"error": str(e)}), 500

if __name__ == '__main__':
    app.run(host='127.0.0.1', port=5001)
