package mail

import (
	"embed"
	"fmt"
	htmltemplate "html/template"
	"strings"
	texttemplate "text/template"
)

//go:embed templates/*.html templates/*.txt
var templateFS embed.FS

var (
	verifyHTML = htmltemplate.Must(htmltemplate.ParseFS(templateFS, "templates/layout.html", "templates/verify_email.html"))
	verifyText = texttemplate.Must(texttemplate.ParseFS(templateFS, "templates/verify_email.txt"))
	resetHTML  = htmltemplate.Must(htmltemplate.ParseFS(templateFS, "templates/layout.html", "templates/password_reset.html"))
	resetText  = texttemplate.Must(texttemplate.ParseFS(templateFS, "templates/password_reset.txt"))
)

// VerificationCode renders the e-mail carrying the 6-digit verification code.
// The code is deliberately absent from the subject so lock screens do not show it.
func VerificationCode(to, code string) (Message, error) {
	if len(code) == 6 {
		code = code[:3] + " " + code[3:]
	}
	return render(to, "ServerHelm doğrulama kodun", verifyHTML, verifyText, struct{ Code string }{code})
}

// PasswordReset renders the e-mail carrying the password reset link.
func PasswordReset(to, link string) (Message, error) {
	return render(to, "ServerHelm parolanı sıfırla", resetHTML, resetText, struct{ Link string }{link})
}

func render(to, subject string, html *htmltemplate.Template, text *texttemplate.Template, data any) (Message, error) {
	var h, t strings.Builder
	if err := html.ExecuteTemplate(&h, "layout.html", data); err != nil {
		return Message{}, fmt.Errorf("render html mail: %w", err)
	}
	if err := text.Execute(&t, data); err != nil {
		return Message{}, fmt.Errorf("render text mail: %w", err)
	}
	return Message{To: to, Subject: subject, HTML: h.String(), Text: t.String()}, nil
}
