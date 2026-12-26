import plistlib, uuid, pathlib, sys

def uid():
    return str(uuid.uuid4()).upper()

def token(ref):
    return {"Value": ref, "WFSerializationType": "WFTextTokenAttachment"}

def text_token(ref):
    return {"Value": {"string": "\ufffc", "attachmentsByRange": {"{0, 1}": ref}}, "WFSerializationType": "WFTextTokenString"}

def output(id_, name):
    return {"Type":"ActionOutput", "OutputUUID":id_, "OutputName":name}

def conditional(group, mode, ref=None):
    params={"GroupingIdentifier":group,"WFControlFlowMode":mode}
    if ref:
        params.update({"WFCondition":100,"WFInput":{"Type":"Variable","Variable":token(ref)}})
    return action("conditional", **params)

def action(name, **params):
    return {"WFWorkflowActionIdentifier":"is.workflow.actions."+name,"WFWorkflowActionParameters":params}

input_ref={"Type":"ExtensionInput"}
urls=uid()
match=uid()
ig_match=uid()
download=uid()
url_branch=uid()
direct_branch=uid()
ig_branch=uid()

actions=[
    action("detect.link", WFInput=text_token(input_ref), UUID=urls),
    conditional(url_branch,0,output(urls,"URLs")),
    action("text.match", WFInput=token(output(urls,"URLs")), WFMatchTextPattern=r"(?i)^https://[^\s]+\.(mp4|mov|m4v)(?:\?[^\s]*)?$", WFMatchTextCaseSensitive=False,UUID=match),
    conditional(direct_branch,0,output(match,"Text Matches")),
    action("alert",WFAlertActionTitle="Insta Saver",WFAlertActionMessage="Télécharger uniquement une vidéo personnelle ou autorisée par son auteur.",WFAlertActionCancelButtonShown=True),
    action("downloadurl", WFURL=text_token(output(match,"Text Matches")), WFHTTPMethod="GET", UUID=download),
    action("savetocameraroll", WFInput=token(output(download,"Contents of URL"))),
    conditional(direct_branch,1),
    action("text.match", WFInput=token(output(urls,"URLs")), WFMatchTextPattern=r"(?i)^https://(?:www\.)?instagram\.com/[^\s]+$", WFMatchTextCaseSensitive=False,UUID=ig_match),
    conditional(ig_branch,0,output(ig_match,"Text Matches")),
    action("alert",WFAlertActionTitle="Instagram",WFAlertActionMessage="Ce lien est une page Instagram, pas un fichier vidéo. Ouvrez le Reel, touchez Partager puis Télécharger si disponible. Instagram l'enregistre dans Photos.",WFAlertActionCancelButtonShown=True),
    action("openurl",WFInput=token(output(ig_match,"Text Matches"))),
    conditional(ig_branch,1),
    action("alert",WFAlertActionTitle="Lien non compatible", WFAlertActionMessage="Partagez une vidéo ou un lien HTTPS direct MP4/MOV autorisé.", WFAlertActionCancelButtonShown=False),
    conditional(ig_branch,2),
    conditional(direct_branch,2),
    conditional(url_branch,1),
    action("savetocameraroll",WFInput=token(input_ref)),
    conditional(url_branch,2)
]
workflow={
    "WFWorkflowClientVersion":"2702",
    "WFWorkflowMinimumClientVersion":900,
    "WFWorkflowMinimumClientVersionString":"900",
    "WFWorkflowName":"Insta Saver",
    "WFWorkflowIcon":{"WFWorkflowIconStartColor":4282601983,"WFWorkflowIconGlyphNumber":59511},
    "WFWorkflowTypes":["ActionExtension"],
    "WFWorkflowInputContentItemClasses":["WFURLContentItem","WFStringContentItem","WFAVAssetContentItem","WFImageContentItem"],
    "WFWorkflowHasShortcutInputVariables":True,
    "WFWorkflowImportQuestions":[],
    "WFWorkflowActions":actions,
}
path=pathlib.Path(sys.argv[1] if len(sys.argv)>1 else "Insta Saver.unsigned.shortcut")
path.parent.mkdir(parents=True,exist_ok=True)
path.write_bytes(plistlib.dumps(workflow,fmt=plistlib.FMT_BINARY,sort_keys=False))
assert plistlib.loads(path.read_bytes())==workflow
print(f"Created {path}: {len(actions)} actions, {path.stat().st_size} bytes")
