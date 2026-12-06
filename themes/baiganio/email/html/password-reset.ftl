<#import "template.ftl" as layout>
<@layout.emailLayout preheader=msg("bgResetPreheader")>
<@layout.heading text=msg("bgResetHeading")/>
<@layout.greeting/>
<@layout.p>${msg("bgResetIntro", realmName)}</@layout.p>
<@layout.button href=link label=msg("bgResetButton")/>
<@layout.small>${msg("bgLinkExpires", linkExpirationFormatter(linkExpiration))}</@layout.small>
<@layout.small>${msg("bgResetNotYou")}</@layout.small>
</@layout.emailLayout>
