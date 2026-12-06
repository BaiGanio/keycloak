<#-- BaiGanio email frame. Mail apps drop <style>, so all styles are inline.
     Colours match the login theme (design H2): slate #2b333f, gold #d9a441. -->
<#macro emailLayout preheader="">
<!DOCTYPE html>
<html lang="${locale.language}" dir="${(ltr)?then('ltr','rtl')}">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light">
<meta name="supported-color-schemes" content="light">
<title>${realmName!"BaiGanio"}</title>
</head>
<body style="margin:0;padding:0;background-color:#f1eee6;">
<#if preheader?has_content><div style="display:none;max-height:0;overflow:hidden;opacity:0;color:#f1eee6;">${preheader}</div></#if>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background-color:#f1eee6;">
  <tr>
    <td align="center" style="padding:32px 12px;">
      <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:600px;">
        <tr>
          <td style="background-color:#2b333f;border-radius:12px 12px 0 0;padding:20px 28px;">
            <table role="presentation" cellpadding="0" cellspacing="0" border="0">
              <tr>
                <td style="background-color:#ffffff;border-radius:8px;padding:4px;line-height:0;">
                  <img src="https://baiganio.github.io/images/Ganio.jpg" width="48" height="51" alt="" style="display:block;border:0;width:48px;height:51px;">
                </td>
                <td style="padding-left:16px;font-family:Marcellus,Georgia,'Times New Roman',serif;font-size:26px;letter-spacing:.02em;color:#e2b75e;">BaiGanio</td>
              </tr>
            </table>
          </td>
        </tr>
        <tr>
          <td style="background-color:#ffffff;border-top:3px solid #d9a441;border-radius:0 0 12px 12px;padding:32px 28px;font-family:'Albert Sans',-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;font-size:16px;line-height:1.6;color:#1c1a14;">
            <#nested>
          </td>
        </tr>
        <tr>
          <td style="padding:24px 28px 0;font-family:'Albert Sans',-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;font-size:12px;line-height:1.6;color:#6b6f76;text-align:center;">
            ${msg("bgFooterWhy")}<br>
            ${msg("bgFooterNoReply")}
          </td>
        </tr>
      </table>
    </td>
  </tr>
</table>
</body>
</html>
</#macro>

<#macro heading text>
<h1 style="margin:0 0 16px;font-family:Marcellus,Georgia,'Times New Roman',serif;font-weight:400;font-size:28px;line-height:1.2;color:#1c1a14;">${text}</h1>
</#macro>

<#-- "Hello Anna," when the person gave a first name; "Hello," when not (names are optional). -->
<#macro greeting>
<p style="margin:0 0 16px;"><#if (user.firstName)?has_content>${msg("bgHelloName", user.firstName)}<#else>${msg("bgHello")}</#if></p>
</#macro>

<#macro p>
<p style="margin:0 0 16px;"><#nested></p>
</#macro>

<#macro small>
<p style="margin:0 0 12px;font-size:13px;line-height:1.5;color:#6b6f76;"><#nested></p>
</#macro>

<#-- One clear button, plus the plain link for mail apps that block buttons. -->
<#macro button href label>
<table role="presentation" cellpadding="0" cellspacing="0" border="0" style="margin:24px 0;">
  <tr>
    <td style="background-color:#d9a441;border-radius:8px;">
      <a href="${href}" target="_blank" style="display:inline-block;padding:14px 28px;font-family:'Albert Sans',-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;font-size:16px;font-weight:600;color:#1c1a14;text-decoration:none;border-radius:8px;">${label}</a>
    </td>
  </tr>
</table>
<p style="margin:0 0 20px;font-size:13px;line-height:1.5;color:#6b6f76;">${msg("bgLinkFallback")}<br><a href="${href}" target="_blank" style="color:#8a6420;word-break:break-all;">${href}</a></p>
</#macro>
