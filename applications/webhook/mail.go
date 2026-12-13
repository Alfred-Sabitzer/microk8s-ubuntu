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
	"net/mail"
	"net/smtp"
	"net/textproto"
	"os"
	"strings"
	"time"

	"github.com/ProtonMail/gopenpgp/v2/helper"
)

type Config struct {
	SMTPHost string `json:"smtp_host"`
	SMTPPort string `json:"smtp_port"`
	SMTPTo 	 string `json:"smtp_to"`
	SMTPFrom string `json:"smtp_from"`
	SMTPPass string `json:"smtp_pass"`

	Subject string `json:"subject"`
	Body    string `json:"body"`

	RecipientPublicKeyPath string `json:"recipient_public_key_path"`
	SenderPublicKeyPath    string `json:"sender_public_key_path"`
	SenderPrivateKeyPath   string `json:"sender_private_key_path"`
	SenderPrivateKeyPass   string `json:"sender_private_key_pass"`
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
		"sender_private_key_pass":   cfg.SenderPrivateKeyPass,
	}

	for name, value := range required {
		if value == "" {
			log.Fatalf("Missing configuration value: %s", name)
		}
	}

	if cfg.SMTPPort == "" {
		cfg.SMTPPort = "587"
	}

	cfg.Subject = "Das ist eine verschlüsselte E-Mail"
	cfg.Body = "Dies ist der Inhalt der verschlüsselten E-Mail.\n\nMit freundlichen Grüßen,\nIhr Team"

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
	recipientPublicKey string,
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

	// 2. Encrypt for recipient and sign with sender key.

	armored, err := helper.EncryptSignMessageArmored(
		recipientPublicKey,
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

	recipientPublicKey, err := readKey(c.RecipientPublicKeyPath)
	if err != nil {
		return fmt.Errorf("read recipient public key: %w", err)
	}

	senderPublicKey, err := readKey(c.SenderPublicKeyPath)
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
		recipientPublicKey,
		senderPublicKey,
		senderPrivateKey,
		c.SenderPrivateKeyPass,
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

// ------------------------------------------------------------
// Main
// ------------------------------------------------------------

func main() {
	loadConfig()

	if err := sendEncryptedMail(); err != nil {
		log.Fatalf("Mail failed: %v", err)
	}

	log.Println("Encrypted and signed email sent successfully")
}