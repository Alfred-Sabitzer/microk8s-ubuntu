package main

import (
	"bytes"
	"crypto/rand"
	"crypto/tls"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"mime"
	"mime/multipart"
	"net"
	"net/http"
	"net/mail"
	"net/smtp"
	"net/textproto"
	"os"
	"strings"
	"time"

	"github.com/ProtonMail/gopenpgp/v2/helper"
	"github.com/prometheus/client_golang/prometheus"
	"github.com/prometheus/client_golang/prometheus/promauto"
	"github.com/prometheus/client_golang/prometheus/promhttp"
)

// --- PROMETHEUS METRICS ---
var (
	webhooksTotal = promauto.NewCounterVec(
		prometheus.CounterOpts{
			Name: "alertmanager_webhook_requests_total",
			Help: "Total number of processed Alertmanager webhook requests",
		},
		[]string{"channel", "status"},
	)
)

// Example webhook.json:
// {
//   "listen_addr": "127.0.0.1:8080",
//   "nc_url": "https://nextcloud.example.com",
//   "room_token": "replace-with-room-token",
//   "bot_secret": "replace-with-bot-secret",
//   "smtp_host": "smtp.example.com",
//   "smtp_port": "587",
//   "smtp_user": "alerts@example.com",
//   "smtp_pass": "replace-with-smtp-password",
//   "SMTPTo": "ops@example.com",
//   "public_key_path": "/etc/alertmanager/admin_pubkey.asc",
//   "private_key_path": "/etc/alertmanager/server_privkey.asc",
//   "private_key_pass": "replace-with-private-key-passphrase"
// }

// --- CONFIGURATION STRUCT ---
type Config struct {
	SMTPHost string `json:"smtp_host"`
	SMTPPort string `json:"smtp_port"`
	SMTPTo 	 string `json:"smtp_to"`
	SMTPFrom string `json:"smtp_from"`
	SMTPPass string `json:"smtp_pass"`

	Subject string `json:"subject"`
	Body    string `json:"body"`

	RecipientPublicKeyPath  string `json:"recipient_public_key_path"`
	SenderPublicKeyPath    	string `json:"sender_public_key_path"`
	SenderPrivateKeyPath   	string `json:"sender_private_key_path"`
	SenderSenderPrivateKeyPass   	string `json:"sender_private_key_pass"`

	Listen_addr 			string `json:"listen_addr"`
  	NC_URL 					string `json:"nc_url"`
	Room_TOKEN 				string `json:"room_token"`
  	Bot_USER 				string `json:"bot_user"`
  	Bot_PASS 				string `json:"bot_pass"`
}

var cfg Config

// ------------------------------------------------------------
// Configuration
// ------------------------------------------------------------

func loadConfig() {
	configPath := os.Getenv("CONFIG_FILE")
	if configPath == "" {
		configPath = "./secrets/config.json"
	}

	data, err := os.ReadFile(configPath)
	if err != nil {
		log.Fatalf("Read config: %v", err)
	}

	if err := json.Unmarshal(data, &cfg); err != nil {
		log.Fatalf("Parse config: %v", err)
	}


	required := map[string]string{
		"smtp_host":                 cfg.SMTPHost,
		"smtp_port":                 cfg.SMTPPort,
		"smtp_from":                 cfg.SMTPFrom,
		"smtp_pass":                 cfg.SMTPPass,
		"smtp_to":                   cfg.SMTPTo,
		"subject":                   cfg.Subject,
		"recipient_public_key_path": cfg.RecipientPublicKeyPath,
		"sender_public_key_path":    cfg.SenderPublicKeyPath,
		"sender_private_key_path":   cfg.SenderPrivateKeyPath,
		"sender_private_key_pass":   cfg.SenderSenderPrivateKeyPass,
		"listen_addr":               cfg.Listen_addr,
		"nc_url":                    cfg.NC_URL,
		"room_token":                cfg.Room_TOKEN,
		"bot_user":                  cfg.Bot_USER,
		"bot_pass":                  cfg.Bot_PASS,
	}

	for name, value := range required {
		if value == "" {
			log.Fatalf("Missing configuration value: %s", name)
		}
	}

	if cfg.SMTPPort == "" {
		cfg.SMTPPort = "587"
	}

	cfg.Subject = fmt.Sprintf("This encrypted mail is not configured - %s", time.Now().Format(time.RFC3339))
	cfg.Body = "This mail body is not configured.\n\nPlease contact your administrator for more information.\nSincerely,\nyour Technical Team"
}


func getEnv(key, fallback string) string {
	if val, ok := os.LookupEnv(key); ok && val != "" {
		return val
	}
	return fallback
}

// --- ALERTMANAGER PAYLOAD STRUCTS ---
type AlertmanagerPayload struct {
	Status       string            `json:"status"`
	CommonLabels map[string]string `json:"commonLabels"`
	Alerts       []Alert           `json:"alerts"`
}

type Alert struct {
	Status      string            `json:"status"`
	Labels      map[string]string `json:"labels"`
	Annotations map[string]string `json:"annotations"`
	StartsAt    string            `json:"startsAt"`
}

// ------------------------------------------------------------
// Helpers
// ------------------------------------------------------------

func normalizeCRLF(s string) string {
	s = strings.ReplaceAll(s, "\r\n", "\n")
	s = strings.ReplaceAll(s, "\r", "\n")
	return strings.ReplaceAll(s, "\n", "\r\n")
}

func readKey(path string) (string, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return "", err
	}

	return normalizeCRLF(strings.TrimSpace(string(data))) + "\r\n", nil
}

func newMessageID(domain string) (string, error) {
	random := make([]byte, 16)

	if _, err := rand.Read(random); err != nil {
		return "", err
	}

	return fmt.Sprintf("<%s@%s>", hex.EncodeToString(random), domain), nil
}

// ------------------------------------------------------------
// OpenPGP armor decoding
// ------------------------------------------------------------

func unarmor(armored string) ([]byte, error) {
	lines := strings.Split(armored, "\n")

	var encoded strings.Builder
	inBody := false
	foundBegin := false

	for _, line := range lines {
		line = strings.TrimSpace(line)

		if strings.HasPrefix(line, "-----BEGIN ") {
			foundBegin = true
			continue
		}

		if !foundBegin {
			continue
		}

		if !inBody {
			if line == "" {
				inBody = true
			}
			continue
		}

		if strings.HasPrefix(line, "-----END ") {
			break
		}

		if strings.HasPrefix(line, "=") {
			continue
		}

		encoded.WriteString(line)
	}

	if !foundBegin || !inBody {
		return nil, fmt.Errorf("invalid ASCII-armored key")
	}

	return base64.StdEncoding.DecodeString(encoded.String())
}

// ------------------------------------------------------------
// Autocrypt header
// ------------------------------------------------------------

func autocryptHeader(address string, publicKey string) (string, error) {
	rawKey, err := unarmor(publicKey)
	if err != nil {
		return "", err
	}

	keydata := base64.StdEncoding.EncodeToString(rawKey)

	var result strings.Builder

	result.WriteString("Autocrypt: addr=")
	result.WriteString(strings.ToLower(address))
	result.WriteString("; keydata=\r\n")

	for len(keydata) > 64 {
		result.WriteString(" ")
		result.WriteString(keydata[:64])
		result.WriteString("\r\n")
		keydata = keydata[64:]
	}

	result.WriteString(" ")
	result.WriteString(keydata)
	result.WriteString("\r\n")

	return result.String(), nil
}

// ------------------------------------------------------------
// Protected plaintext
// ------------------------------------------------------------

func buildProtectedPlaintext(
	from string,
	to string,
	subject string,
	body string,
	messageID string,
	date string,
	autocrypt string,
	publicKey string,
) ([]byte, error) {

	var content bytes.Buffer
	writer := multipart.NewWriter(&content)

	boundary := writer.Boundary()

	// --------------------------------------------------------
	// Part 1: Message text
	// --------------------------------------------------------

	textHeader := make(textproto.MIMEHeader)

	textHeader.Set(
		"Content-Type",
		"text/plain; charset=UTF-8; format=flowed",
	)

	textHeader.Set(
		"Content-Transfer-Encoding",
		"8bit",
	)

	textPart, err := writer.CreatePart(textHeader)
	if err != nil {
		return nil, err
	}

	if _, err := io.WriteString(
		textPart,
		normalizeCRLF(body),
	); err != nil {
		return nil, err
	}

	// --------------------------------------------------------
	// Part 2: Public key attachment
	// --------------------------------------------------------

	keyHeader := make(textproto.MIMEHeader)

	keyHeader.Set(
		"Content-Type",
		`application/pgp-keys; name="publickey.asc"`,
	)

	keyHeader.Set(
		"Content-Disposition",
		`attachment; filename="publickey.asc"`,
	)

	keyHeader.Set(
		"Content-Description",
		"OpenPGP public key",
	)

	keyHeader.Set(
		"Content-Transfer-Encoding",
		"7bit",
	)

	keyPart, err := writer.CreatePart(keyHeader)
	if err != nil {
		return nil, err
	}

	if _, err := io.WriteString(keyPart, publicKey); err != nil {
		return nil, err
	}

	if err := writer.Close(); err != nil {
		return nil, err
	}

	// --------------------------------------------------------
	// Protected message headers
	// --------------------------------------------------------

	var result bytes.Buffer

	fmt.Fprintf(
		&result,
		"Content-Type: multipart/mixed; boundary=%q; "+
			"protected-headers=\"v1\"; hp=\"cipher\"\r\n",
		boundary,
	)

	fmt.Fprintf(&result, "Message-ID: %s\r\n", messageID)
	fmt.Fprintf(&result, "Date: %s\r\n", date)
	result.WriteString("MIME-Version: 1.0\r\n")
	result.WriteString("User-Agent: Mozilla Thunderbird\r\n")
	result.WriteString("Content-Language: de-AT\r\n")

	fmt.Fprintf(&result, "To: %s\r\n", to)
	fmt.Fprintf(&result, "From: %s\r\n", from)

	result.WriteString(autocrypt)

	fmt.Fprintf(
		&result,
		"Subject: %s\r\n",
		mime.QEncoding.Encode("UTF-8", subject),
	)

	result.WriteString("\r\n")
	result.Write(content.Bytes())

	return result.Bytes(), nil
}

// ------------------------------------------------------------
// PGP/MIME wrapper
// ------------------------------------------------------------

func buildEncryptedMIME(armored string) ([]byte, string, error) {
	var content bytes.Buffer

	writer := multipart.NewWriter(&content)
	boundary := writer.Boundary()

	// --------------------------------------------------------
	// Part 1: PGP/MIME version
	// --------------------------------------------------------

	versionHeader := make(textproto.MIMEHeader)

	versionHeader.Set(
		"Content-Type",
		"application/pgp-encrypted",
	)

	versionHeader.Set(
		"Content-Description",
		"PGP/MIME version identification",
	)

	versionPart, err := writer.CreatePart(versionHeader)
	if err != nil {
		return nil, "", err
	}

	if _, err := io.WriteString(versionPart, "Version: 1\r\n"); err != nil {
		return nil, "", err
	}

	// --------------------------------------------------------
	// Part 2: Encrypted OpenPGP message
	// --------------------------------------------------------

	encryptedHeader := make(textproto.MIMEHeader)

	encryptedHeader.Set(
		"Content-Type",
		`application/octet-stream; name="encrypted.asc"`,
	)

	encryptedHeader.Set(
		"Content-Description",
		"OpenPGP encrypted message",
	)

	encryptedHeader.Set(
		"Content-Disposition",
		`inline; filename="encrypted.asc"`,
	)

	encryptedPart, err := writer.CreatePart(encryptedHeader)
	if err != nil {
		return nil, "", err
	}

	if _, err := io.WriteString(
		encryptedPart,
		normalizeCRLF(armored),
	); err != nil {
		return nil, "", err
	}

	if err := writer.Close(); err != nil {
		return nil, "", err
	}

	return content.Bytes(), boundary, nil
}

// ------------------------------------------------------------
// Complete email
// ------------------------------------------------------------

func buildMessage(
	from *mail.Address,
	to *mail.Address,
	subject string,
	body string,
	SMTPToPublicKey string,
	senderPublicKey string,
	senderPrivateKey string,
	passphrase string,
) ([]byte, error) {

	now := time.Now()

	date := now.Format(time.RFC1123Z)

	domain := strings.SplitN(from.Address, "@", 2)
	if len(domain) != 2 {
		return nil, fmt.Errorf("invalid sender address")
	}

	messageID, err := newMessageID(domain[1])
	if err != nil {
		return nil, err
	}

	autocrypt, err := autocryptHeader(
		from.Address,
		senderPublicKey,
	)
	if err != nil {
		return nil, fmt.Errorf("Autocrypt: %w", err)
	}

	// 1. Build the protected plaintext.

	plaintext, err := buildProtectedPlaintext(
		from.String(),
		to.String(),
		subject,
		body,
		messageID,
		date,
		autocrypt,
		senderPublicKey,
	)

	if err != nil {
		return nil, err
	}

	// 2. Encrypt for SMTPTo and sign with sender key.

	armored, err := helper.EncryptSignMessageArmored(
		SMTPToPublicKey,
		senderPrivateKey,
		[]byte(passphrase),
		string(plaintext),
	)

	if err != nil {
		return nil, fmt.Errorf("PGP encrypt/sign: %w", err)
	}

	// 3. Build PGP/MIME body.

	encryptedBody, boundary, err := buildEncryptedMIME(armored)
	if err != nil {
		return nil, err
	}

	// 4. Build outer email headers.

	var message bytes.Buffer

	fmt.Fprintf(&message, "Message-ID: %s\r\n", messageID)
	fmt.Fprintf(&message, "Date: %s\r\n", date)
	message.WriteString("MIME-Version: 1.0\r\n")
	message.WriteString("User-Agent: Mozilla Thunderbird\r\n")
	message.WriteString("Content-Language: de-AT\r\n")

	fmt.Fprintf(&message, "To: %s\r\n", to.String())
	fmt.Fprintf(&message, "From: %s\r\n", from.String())

	message.WriteString(autocrypt)

	// Hide the actual subject in the outer headers.
	message.WriteString("Subject: ...\r\n")

	fmt.Fprintf(
		&message,
		"Content-Type: multipart/encrypted;\r\n"+
			" protocol=\"application/pgp-encrypted\";\r\n"+
			" boundary=%q\r\n",
		boundary,
	)

	message.WriteString("\r\n")

	message.WriteString(
		"This is an OpenPGP/MIME encrypted message (RFC 4880 and 3156)\r\n",
	)

	message.Write(encryptedBody)

	return message.Bytes(), nil
}

// ------------------------------------------------------------
// SMTP
// ------------------------------------------------------------

func tlsConfig() *tls.Config {
	return &tls.Config{
		ServerName: cfg.SMTPHost,
		MinVersion: tls.VersionTLS12,
	}
}

func connectSMTPClient() (*smtp.Client, error) {
	address := net.JoinHostPort(cfg.SMTPHost, cfg.SMTPPort)

	dialer := &net.Dialer{
		Timeout: 20 * time.Second,
	}

	switch cfg.SMTPPort {

	case "465":
		conn, err := tls.DialWithDialer(
			dialer,
			"tcp",
			address,
			tlsConfig(),
		)
		if err != nil {
			return nil, err
		}

		client, err := smtp.NewClient(conn, cfg.SMTPHost)
		if err != nil {
			conn.Close()
			return nil, err
		}

		return client, nil

	case "587":
		conn, err := dialer.Dial("tcp", address)
		if err != nil {
			return nil, err
		}

		client, err := smtp.NewClient(conn, cfg.SMTPHost)
		if err != nil {
			conn.Close()
			return nil, err
		}

		if err := client.StartTLS(tlsConfig()); err != nil {
			client.Close()
			return nil, err
		}

		return client, nil

	default:
		return nil, fmt.Errorf(
			"unsupported SMTP port: %s",
			cfg.SMTPPort,
		)
	}
}

// ------------------------------------------------------------
// Send email
// ------------------------------------------------------------

// SendEncryptedMail sends an encrypted and signed email using the supplied configuration.
// It is the reusable, non-global entry point for callers that include this file.
func SendEncryptedMail(c Config) error {
	if c.SMTPPort == "" {
		c.SMTPPort = "587"
	}

	from, err := mail.ParseAddress(c.SMTPFrom)
	if err != nil {
		return fmt.Errorf("invalid From address: %w", err)
	}

	to, err := mail.ParseAddress(c.SMTPTo)
	if err != nil {
		return fmt.Errorf("invalid To address: %w", err)
	}

	SMTPToPublicKey, err := readKey(c.RecipientPublicKeyPath)
	if err != nil {
		return fmt.Errorf("read SMTPTo public key: %w", err)
	}

	senderPublicKey, err := readKey(c.SenderPublicKeyPath )
	if err != nil {
		return fmt.Errorf("read sender public key: %w", err)
	}

	senderPrivateKey, err := readKey(c.SenderPrivateKeyPath)
	if err != nil {
		return fmt.Errorf("read sender private key: %w", err)
	}

	message, err := buildMessage(
		from,
		to,
		c.Subject,
		c.Body,
		SMTPToPublicKey,
		senderPublicKey,
		senderPrivateKey,
		c.SenderSenderPrivateKeyPass,
	)
	if err != nil {
		return fmt.Errorf("build email: %w", err)
	}

	if debugPath := os.Getenv("DEBUG_EML"); debugPath != "" {
		if err := os.WriteFile(debugPath, message, 0600); err != nil {
			return err
		}
		log.Printf("EML saved to %s", debugPath)
	}

	client, err := connectSMTPClientWithConfig(c)
	if err != nil {
		return fmt.Errorf("SMTP connection: %w", err)
	}
	defer client.Close()

	auth := smtp.PlainAuth("", c.SMTPFrom, c.SMTPPass, c.SMTPHost)
	if err := client.Auth(auth); err != nil {
		return fmt.Errorf("SMTP authentication: %w", err)
	}
	if err := client.Mail(from.Address); err != nil {
		return err
	}
	if err := client.Rcpt(to.Address); err != nil {
		return err
	}

	writer, err := client.Data()
	if err != nil {
		return err
	}
	if _, err := writer.Write(message); err != nil {
		_ = writer.Close()
		return err
	}
	if err := writer.Close(); err != nil {
		return err
	}

	return client.Quit()
}

func sendEncryptedMail() error {
	return SendEncryptedMail(cfg)
}

func tlsConfigWithConfig(c Config) *tls.Config {
	return &tls.Config{
		ServerName: c.SMTPHost,
		MinVersion: tls.VersionTLS12,
	}
}

func connectSMTPClientWithConfig(c Config) (*smtp.Client, error) {
	address := net.JoinHostPort(c.SMTPHost, c.SMTPPort)
	dialer := &net.Dialer{Timeout: 20 * time.Second}

	switch c.SMTPPort {
	case "465":
		conn, err := tls.DialWithDialer(dialer, "tcp", address, tlsConfigWithConfig(c))
		if err != nil {
			return nil, err
		}
		client, err := smtp.NewClient(conn, c.SMTPHost)
		if err != nil {
			_ = conn.Close()
			return nil, err
		}
		return client, nil

	case "587":
		conn, err := dialer.Dial("tcp", address)
		if err != nil {
			return nil, err
		}
		client, err := smtp.NewClient(conn, c.SMTPHost)
		if err != nil {
			_ = conn.Close()
			return nil, err
		}
		if err := client.StartTLS(tlsConfigWithConfig(c)); err != nil {
			client.Close()
			return nil, err
		}
		return client, nil

	default:
		return nil, fmt.Errorf("unsupported SMTP port: %s", c.SMTPPort)
	}
}

func main() {
	loadConfig()

	// Operational endpoints
	http.HandleFunc("/healthz", healthzHandler)
	http.Handle("/metrics", promhttp.Handler())

	// Alertmanager webhook endpoints
	http.HandleFunc("/webhook/nextcloud", nextcloudHandler)
	http.HandleFunc("/webhook/email", emailHandler)
	http.HandleFunc("/webhook/duplicati", duplicatiHandler)
	http.HandleFunc("/webhook/test", TestHandler)

	log.Printf("Starting webhook server on %s...", cfg.Listen_addr)
	log.Fatal(http.ListenAndServe(cfg.Listen_addr, nil))
}

// --- HEALTH CHECK HANDLER ---
func healthzHandler(w http.ResponseWriter, r *http.Request) {
	// Verify that both PGP key files are accessible
	if _, err := os.Stat(cfg.SenderPublicKeyPath); err != nil {
		http.Error(w, "Public PGP key unreadable", http.StatusServiceUnavailable)
		return
	}
	if _, err := os.Stat(cfg.SenderPrivateKeyPath); err != nil {
		http.Error(w, "Private PGP key unreadable", http.StatusServiceUnavailable)
		return
	}
	w.WriteHeader(http.StatusOK)
	w.Write([]byte("ok\n"))
}

// --- NEXTCLOUD TALK HANDLER ---
func nextcloudHandler(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, "Method not allowed", http.StatusMethodNotAllowed)
		return
	}

	var payload AlertmanagerPayload
	if err := json.NewDecoder(r.Body).Decode(&payload); err != nil {
		webhooksTotal.WithLabelValues("nextcloud", "bad_request").Inc()
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}

	var sb strings.Builder
	sb.WriteString(fmt.Sprintf("🚨 **[%s] Critical System Alert**\n", strings.ToUpper(payload.Status)))
	for _, alert := range payload.Alerts {
		name := alert.Labels["alertname"]
		instance := alert.Labels["instance"]
		summary := alert.Annotations["summary"]
		sb.WriteString(fmt.Sprintf("- **%s** on `%s`: %s\n", name, instance, summary))
	}

	if err := sendToNextcloud(sb.String()); err != nil {
		log.Printf("Nextcloud error: %v", err)
		webhooksTotal.WithLabelValues("nextcloud", "error").Inc()
		http.Error(w, "Failed to send to Nextcloud", http.StatusInternalServerError)
		return
	}

	webhooksTotal.WithLabelValues("nextcloud", "success").Inc()
	w.WriteHeader(http.StatusOK)
}

func sendToNextcloud(message string) error {
	// WICHTIG: /chat/ statt /bot/ und ohne /message am Ende!
	url := fmt.Sprintf("%s/ocs/v2.php/apps/spreed/api/v1/chat/%s", strings.TrimRight(cfg.NC_URL, "/"), cfg.Room_TOKEN)

	bodyBytes, err := json.Marshal(map[string]string{"message": message})
	if err != nil {
		return err
	}

	req, err := http.NewRequest(http.MethodPost, url, bytes.NewBuffer(bodyBytes))
	if err != nil {
		return err
	}

	// Authentifizierung über Benutzername & App-Passwort
	req.SetBasicAuth(cfg.Bot_USER, cfg.Bot_PASS)
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "application/json")
	req.Header.Set("OCS-APIRequest", "true")

	client := &http.Client{Timeout: 10 * time.Second}
	resp, err := client.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()

	if resp.StatusCode >= 300 {
		return fmt.Errorf("unexpected status code: %d", resp.StatusCode)
	}
	return nil
}


// --- EMAIL & SIGNED PGP/MIME HANDLER ---
func emailHandler(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, "Method not allowed", http.StatusMethodNotAllowed)
		return
	}

	var payload AlertmanagerPayload
	if err := json.NewDecoder(r.Body).Decode(&payload); err != nil {
		webhooksTotal.WithLabelValues("email", "bad_request").Inc()
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}

	// log.Printf("EmailHandler called with payload: %v", payload)

	status := strings.ToUpper(payload.Status)
	alertname := payload.CommonLabels["alertname"]
	severity := payload.CommonLabels["severity"]

	// 1. Build inner MIME part
	var innerMIME strings.Builder

	innerMIME.WriteString(fmt.Sprintf("Status:   %s\r\n", status))
	innerMIME.WriteString(fmt.Sprintf("Severity: %s\r\n", severity))
	innerMIME.WriteString(fmt.Sprintf("Alert:    %s\r\n", alertname))
	innerMIME.WriteString("\r\n")
	innerMIME.WriteString(strings.Repeat("-", 40))
	innerMIME.WriteString("\r\n")

	for _, alert := range payload.Alerts {
		innerMIME.WriteString(fmt.Sprintf("Instance: %s\r\n", alert.Labels["instance"]))
		innerMIME.WriteString(fmt.Sprintf("StartsAt: %s\r\n", alert.StartsAt))
		innerMIME.WriteString(fmt.Sprintf("Details:  %s\r\n", alert.Annotations["description"]))
		innerMIME.WriteString(strings.Repeat("-", 40))
		innerMIME.WriteString("\r\n")
	}

	cfg.Subject = fmt.Sprintf("[%s] [%s] [%s] - [%s]", status, strings.ToUpper(severity), alertname, time.Now().Format(time.RFC3339))
	cfg.Body = innerMIME.String()

	if err := sendEncryptedMail(); err != nil {
		log.Printf("SMTP error: %v", err)
		webhooksTotal.WithLabelValues("email", "error").Inc()
		http.Error(w, "Failed to send email", http.StatusInternalServerError)
		return
	}
	
	webhooksTotal.WithLabelValues("email", "success").Inc()
	w.WriteHeader(http.StatusOK)
}

// --- DUPLICATI HANDLER ---
type duplicatiExtra struct {
	OperationName             string  `json:"OperationName"`
	BackupName                string  `json:"backup-name"`
	BackupID                  string  `json:"backup-id"`
	MachineID                 string  `json:"machine-id"`
	MachineName               string  `json:"machine-name"`
	OperatingSystem           string  `json:"operating-system"`
	InstallationType           string  `json:"installation-type"`
	EntryAssembly              string  `json:"entry-assembly"`
	DestinationType            string  `json:"destination-type"`
	NextScheduledRun           *string `json:"next-scheduled-run"`
	UpdateChannel              string  `json:"update-channel"`
	OperatingSystemDetailed    string  `json:"operating-system-detailed"`
	DestinationHostSuffix      *string `json:"destination-host-suffix"`
}

type duplicatiPayload struct {
	Extra duplicatiExtra `json:"Extra"`
}

// --- EMAIL & SIGNED PGP/MIME HANDLER for DUPLICATI ---
func duplicatiHandler(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, "Method not allowed", http.StatusMethodNotAllowed)
		return
	}

	var payload json.RawMessage
	if err := json.NewDecoder(r.Body).Decode(&payload); err != nil {
		webhooksTotal.WithLabelValues("email", "bad_request").Inc()
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}
	var prettyJSON bytes.Buffer
	if err := json.Indent(&prettyJSON, payload, "", "  "); err != nil {
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}
	// log.Printf("duplicatiHandler called with payload:\n%s", prettyJSON.String())

	var duplicatipayload duplicatiPayload

	if err := json.Unmarshal(payload, &duplicatipayload); err != nil {
		log.Printf("JSON parse error: %v", err)
		return
	}

	// 1. Build inner MIME part
	var innerMIME strings.Builder

	innerMIME.WriteString(fmt.Sprintf("Backup Name: %s\r\n", duplicatipayload.Extra.BackupName))
	innerMIME.WriteString(fmt.Sprintf("Machine: %s\r\n", duplicatipayload.Extra.MachineName))
	innerMIME.WriteString(fmt.Sprintf("Backup ID: %s\r\n", duplicatipayload.Extra.BackupID))
	innerMIME.WriteString(fmt.Sprintf("Operation: %s\r\n", duplicatipayload.Extra.OperationName))
	innerMIME.WriteString("\r\n")
	innerMIME.WriteString(strings.Repeat("-", 40))
	innerMIME.WriteString("\r\n")
	innerMIME.WriteString(fmt.Sprintf("%s\r\n", prettyJSON.String()))
	innerMIME.WriteString("\r\n")
	innerMIME.WriteString(strings.Repeat("-", 40))
	innerMIME.WriteString("\r\n")

	cfg.Subject = fmt.Sprintf("[%s] [%s] [%s] - [%s]", duplicatipayload.Extra.BackupName, duplicatipayload.Extra.OperationName, duplicatipayload.Extra.MachineName, time.Now().Format(time.RFC3339))
	cfg.Body = innerMIME.String()

	if err := sendEncryptedMail(); err != nil {
		log.Printf("SMTP error: %v", err)
		webhooksTotal.WithLabelValues("email", "error").Inc()
		http.Error(w, "Failed to send email", http.StatusInternalServerError)
		return
	}

	webhooksTotal.WithLabelValues("email", "success").Inc()
	w.WriteHeader(http.StatusOK)
}

// --- TEST HANDLER ---
func TestHandler(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, "Method not allowed", http.StatusMethodNotAllowed)
		return
	}

	var payload json.RawMessage

	if err := json.NewDecoder(r.Body).Decode(&payload); err != nil {
		webhooksTotal.WithLabelValues("email", "bad_request").Inc()
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}

	var prettyJSON bytes.Buffer
	if err := json.Indent(&prettyJSON, payload, "", "  "); err != nil {
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}

	log.Printf("TestHandler called with payload:\n%s", prettyJSON.String())

	w.WriteHeader(http.StatusOK)
}