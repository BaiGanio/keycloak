<#import "template.ftl" as layout>
<@layout.emailLayout preheader=msg("bgUpdateEmailPreheader")>
<@layout.heading text=msg("bgUpdateEmailHeading")/>
<@layout.greeting/>
<@layout.p>${msg("bgUpdateEmailIntro", realmName, newEmail)}</@layout.p>
<@layout.button href=link label=msg("bgUpdateEmailButton")/>
<@layout.small>${msg("bgLinkExpires", linkExpirationFormatter(linkExpiration))}</@layout.small>
<@layout.small>${msg("bgUpdateEmailNotYou")}</@layout.small>
</@layout.emailLayout>
