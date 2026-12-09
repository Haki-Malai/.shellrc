"""Include at the end of Toshy's kbtype_override slice to classify the Keychron receiver."""

keychron_receiver = "Keychron  Keychron Link  Keyboard"
if not any(name.casefold() == keychron_receiver.casefold() for name in keyboards_UserCustom_dct):
    keyboards_UserCustom_dct[keychron_receiver] = "Apple"
