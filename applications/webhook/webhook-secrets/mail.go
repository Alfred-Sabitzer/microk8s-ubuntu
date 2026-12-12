package main

import (
	//"bytes"
	//"crypto/hmac"
	//"crypto/rand"
	//"crypto/sha256"
	//"encoding/base64"
	//"encoding/hex"
	//"encoding/json"
	"fmt"
	"log"
	//"mime/multipart"
	//"net/http"
	"net/smtp"
	//"net/textproto"
	//"os"
	//"strings"
	"time"

	//"github.com/ProtonMail/gopenpgp/v2/helper"
	//"github.com/prometheus/client_golang/prometheus"
	//"github.com/prometheus/client_golang/prometheus/promauto"
	//"github.com/prometheus/client_golang/prometheus/promhttp"
)

func main() {

	//var body bytes.Buffer
	//writer := multipart.NewWriter(&body)

	// log.Printf("PgpMimeEmail with encrypted message: %v", encryptedArmoredBlock)

	//boundary := writer.Boundary()
	headers := fmt.Sprintf(
		"To: %s\r\n"+
			"From: %s\r\n"+
			"Subject: %s\r\n"+
			"Date: %s\r\n"+
			"MIME-Version: 1.0\r\n"+
			"Content-Type: text/plain; charset=UTF-8;\r\n"+
			"Content-Transfer-Encoding: 7bit\r\n"+
			"\r\n"+
			"Das ist ein Test\r\n"+
			"\r\n",
		"alfred@thundermail.com", "Mrv9ojanxvdJ@eclipso.at", "Das ist ein Test", time.Now().Format(time.RFC1123Z),
	)

	auth := smtp.PlainAuth("", "Mrv9ojanxvdJ@eclipso.at", "$YTXc3RhSMs~oLzm9^b4ZbCm9$Ldw^ptyYQXEuq#", "mail.eclipso.de")
	addr := fmt.Sprintf("%s:%s", "mail.eclipso.de", "587")

	log.Printf("PgpMimeEmail full message: %v", headers)
	log.Printf("PgpMimeEmail address: %v", addr)
	log.Printf("PgpMimeEmail auth: %v", auth)

	if err := smtp.SendMail(addr, auth, "Mrv9ojanxvdJ@eclipso.at", []string{"alfred@thundermail.com"}, []byte(headers)); err != nil {
		log.Printf("Error sending email: %v", err)
	}

}