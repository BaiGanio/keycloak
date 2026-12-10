<#-- Aperio: no sign-up. Replaces Keycloak's registration page for client aperio-web (this theme is used by that client only).
     It outputs no form and no url.registrationAction, so nothing here can submit a registration. Words: apNoSignup* in messages_en.properties. -->
<#import "template.ftl" as layout>
<@layout.registrationLayout displayMessage=false; section>
  <#if section = "header">
    ${msg("apNoSignupTitle")}
  <#elseif section = "form">
    <p class="ap-gate-text">${msg("apNoSignupText")}</p>
    <a id="ap-gate-back" class="pf-v5-c-button pf-m-primary pf-m-block" href="${url.loginUrl}">${msg("apBackToSignIn")}</a>
  </#if>
</@layout.registrationLayout>
