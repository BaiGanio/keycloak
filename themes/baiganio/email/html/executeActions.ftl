<#outputformat "plainText">
<#assign requiredActionsText><#if requiredActions??><#list requiredActions><#items as reqActionItem>${msg("requiredAction.${reqActionItem}")}<#sep>, </#sep></#items></#list></#if></#assign>
</#outputformat>
<#import "template.ftl" as layout>
<@layout.emailLayout preheader=msg("bgActionsPreheader")>
<@layout.heading text=msg("bgActionsHeading")/>
<@layout.greeting/>
<@layout.p>${msg("bgActionsIntro", realmName, requiredActionsText)}</@layout.p>
<@layout.button href=link label=msg("bgActionsButton")/>
<@layout.small>${msg("bgLinkExpires", linkExpirationFormatter(linkExpiration))}</@layout.small>
<@layout.small>${msg("bgActionsNotYou")}</@layout.small>
</@layout.emailLayout>
