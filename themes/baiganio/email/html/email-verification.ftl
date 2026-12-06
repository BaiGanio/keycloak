<#import "template.ftl" as layout>
<@layout.emailLayout preheader=msg("bgVerifyPreheader")>
<@layout.heading text=msg("bgVerifyHeading")/>
<@layout.greeting/>
<@layout.p>${msg("bgVerifyIntro", realmName)}</@layout.p>
<@layout.button href=link label=msg("bgVerifyButton")/>
<@layout.small>${msg("bgLinkExpires", linkExpirationFormatter(linkExpiration))}</@layout.small>
<@layout.small>${msg("bgVerifyNotYou")}</@layout.small>
</@layout.emailLayout>
