<#import "template.ftl" as layout>
<@layout.emailLayout preheader=msg("bgTestPreheader")>
<@layout.heading text=msg("bgTestHeading")/>
<@layout.greeting/>
<@layout.p>${msg("bgTestIntro", realmName)}</@layout.p>
<@layout.small>${msg("bgTestNoAction")}</@layout.small>
</@layout.emailLayout>
