local JF = JobForge
JF.Languages = {en = {name = "English", text = {}}}
JF.LanguageOrder = {"en"}

local choice = CreateClientConVar("jobforge_language", "", true, false, "JobForge language code, empty to follow the game")
local cache, cached, patterns, active, seen = {}, 0, {}, nil, {}

function JF.AddLanguage(code, name, text)
    if not JF.Languages[code] then table.insert(JF.LanguageOrder, code) end
    JF.Languages[code] = {name = name, text = text}
    active = nil
end

function JF.CurrentLanguage()
    local code = choice:GetString()
    if JF.Languages[code] then return code end
    local game = GetConVar("gmod_language")
    code = game and string.lower(string.sub(game:GetString(), 1, 2)) or "en"
    return JF.Languages[code] and code or "en"
end

function JF.SetLanguage(code)
    RunConsoleCommand("jobforge_language", code)
    active = nil
    timer.Simple(0, function() JF.RefreshHUD() end)
end
cvars.AddChangeCallback("jobforge_language", function() active = nil end, "JobForge")

local function escape(text) return (string.gsub(text, "[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end

local function activate()
    local code = JF.CurrentLanguage()
    active, cache, cached, patterns = JF.Languages[code].text, {}, 0, {}
    for english, translated in pairs(active) do
        if string.find(english, "%s", 1, true) then
            local parts = string.Explode("%s", english)
            for i, part in ipairs(parts) do parts[i] = escape(part) end
            table.insert(patterns, {"^" .. table.concat(parts, "(.-)") .. "$", translated, #english})
        end
    end
    table.sort(patterns, function(a, b) return a[3] > b[3] end)
end

local function translate(text)
    if active[text] then return active[text] end
    for _, p in ipairs(patterns) do
        local found = {string.match(text, p[1])}
        if #found > 0 then
            local i = 0
            return (string.gsub(p[2], "%%s", function()
                i = i + 1
                return found[i] or ""
            end))
        end
    end
    return text
end

function JF.L(text)
    if not isstring(text) then return text end
    if not active then activate() end
    if cache[text] then return cache[text] end
    if cached > 3000 then cache, cached = {}, 0 end
    cached = cached + 1
    cache[text] = translate(text)
    seen[text] = true
    return cache[text]
end

concommand.Add("jobforge_export_text", function()
    local out = {}
    for text in pairs(seen) do table.insert(out, string.format("[%q] = \"\",", text)) end
    table.sort(out)
    file.Write("jobforge_text.txt", table.concat(out, "\n"))
    print("Saved " .. #out .. " lines to garrysmod/data/jobforge_text.txt")
end)

local rows = {
    {"My jobs", "Mis trabajos", "Mes métiers", "Meine Jobs"},
    {"Shared with me", "Compartidos conmigo", "Partagés avec moi", "Mit mir geteilt"},
    {"Close", "Cerrar", "Fermer", "Schließen"},
    {"You have", "Tienes", "Vous avez", "Du hast"},
    {"Custom jobs", "Trabajos propios", "Métiers personnalisés", "Eigene Jobs"},
    {"Turn off", "Apagar", "Éteindre", "Ausschalten"},
    {"Turn on", "Encender", "Allumer", "Einschalten"},
    {"Turned off", "Apagado", "Éteint", "Ausgeschaltet"},
    {"Turn off \"%s\"?", "¿Apagar \"%s\"?", "Éteindre \"%s\" ?", "\"%s\" ausschalten?"},
    {"Everyone in this job goes back to the server's default job. You can turn it on again any time.", "Todos en este trabajo vuelven al trabajo inicial. Puedes encenderlo de nuevo cuando quieras.", "Tous les joueurs de ce métier reviennent au métier par défaut. Vous pouvez le rallumer à tout moment.", "Alle in diesem Job wechseln zum Standardjob. Du kannst ihn jederzeit wieder einschalten."},
    {"\"%s\" is turned off.", "\"%s\" está apagado.", "\"%s\" est éteint.", "\"%s\" ist ausgeschaltet."},
    {"\"%s\" is turned on.", "\"%s\" está encendido.", "\"%s\" est allumé.", "\"%s\" ist eingeschaltet."},
    {"Needs changes", "Necesita cambios", "À modifier", "Muss geändert werden"},
    {"Blocked until changed", "Bloqueado hasta cambiarlo", "Bloqué jusqu'à modification", "Gesperrt bis zur Änderung"},
    {"\"%s\" needs changing to fit the server's limits:", "\"%s\" debe cambiar para cumplir los límites del servidor:", "\"%s\" doit être modifié pour respecter les limites du serveur :", "\"%s\" muss an die Grenzen des Servers angepasst werden:"},
    {"\"%s\" is outside the server's limits. Ask %s to change it.", "\"%s\" supera los límites del servidor. Pide a %s que lo cambie.", "\"%s\" dépasse les limites du serveur. Demandez à %s de le modifier.", "\"%s\" überschreitet die Grenzen des Servers. Bitte %s, ihn zu ändern."},
    {"The server's limits changed. To save this job:", "Los límites del servidor cambiaron. Para guardar este trabajo:", "Les limites du serveur ont changé. Pour enregistrer ce métier :", "Die Grenzen des Servers haben sich geändert. Um diesen Job zu speichern:"},
    {"Nobody can use it until it's changed.", "Nadie puede usarlo hasta que se cambie.", "Personne ne peut l'utiliser avant modification.", "Niemand kann ihn nutzen, bis er geändert wird."},
    {"You have %s days to change it.", "Tienes %s días para cambiarlo.", "Vous avez %s jours pour le modifier.", "Du hast %s Tage, um ihn zu ändern."},
    {"And %s more. Open Edit to see them all.", "Y %s más. Abre Editar para verlos todos.", "Et %s de plus. Ouvrez Modifier pour tout voir.", "Und %s weitere. Öffne Bearbeiten, um alle zu sehen."},
    {"Remove the weapon %s, it isn't allowed any more.", "Quita el arma %s, ya no está permitida.", "Retirez l'arme %s, elle n'est plus autorisée.", "Entferne die Waffe %s, sie ist nicht mehr erlaubt."},
    {"Pick another player model, the Workshop addon %s isn't allowed any more.", "Elige otro modelo, el addon de Workshop %s ya no está permitido.", "Choisissez un autre modèle, l'addon Workshop %s n'est plus autorisé.", "Wähle ein anderes Modell, das Workshop-Addon %s ist nicht mehr erlaubt."},
    {"Pick another player model, %s isn't allowed any more.", "Elige otro modelo, %s ya no está permitido.", "Choisissez un autre modèle, %s n'est plus autorisé.", "Wähle ein anderes Modell, %s ist nicht mehr erlaubt."},
    {"Lower %s to %s or less (now %s).", "Baja %s a %s o menos (ahora %s).", "Baissez %s à %s ou moins (actuellement %s).", "Senke %s auf %s oder weniger (jetzt %s)."},
    {"%s isn't offered any more. Edit the job and save it.", "%s ya no está disponible. Edita el trabajo y guárdalo.", "%s n'est plus proposé. Modifiez le métier et enregistrez-le.", "%s gibt es nicht mehr. Bearbeite den Job und speichere ihn."},
    {"Remove %s weapon (has %s, the limit is %s).", "Quita %s arma (tiene %s, el límite es %s).", "Retirez %s arme (%s actuellement, la limite est %s).", "Entferne %s Waffe (hat %s, erlaubt sind %s)."},
    {"Remove %s weapons (has %s, the limit is %s).", "Quita %s armas (tiene %s, el límite es %s).", "Retirez %s armes (%s actuellement, la limite est %s).", "Entferne %s Waffen (hat %s, erlaubt sind %s)."},
    {"Remove %s player model (has %s, the limit is %s).", "Quita %s modelo (tiene %s, el límite es %s).", "Retirez %s modèle (%s actuellement, la limite est %s).", "Entferne %s Modell (hat %s, erlaubt sind %s)."},
    {"Remove %s player models (has %s, the limit is %s).", "Quita %s modelos (tiene %s, el límite es %s).", "Retirez %s modèles (%s actuellement, la limite est %s).", "Entferne %s Modelle (hat %s, erlaubt sind %s)."},
    {"Remove %s friend (has %s, the limit is %s).", "Quita %s amigo (tiene %s, el límite es %s).", "Retirez %s ami (%s actuellement, la limite est %s).", "Entferne %s Freund (hat %s, erlaubt sind %s)."},
    {"Remove %s friends (has %s, the limit is %s).", "Quita %s amigos (tiene %s, el límite es %s).", "Retirez %s amis (%s actuellement, la limite est %s).", "Entferne %s Freunde (hat %s, erlaubt sind %s)."},
    {"Marketplace", "Mercado", "Marché", "Marktplatz"},
    {"Custom jobs other players are selling", "Trabajos que venden otros jugadores", "Métiers vendus par d'autres joueurs", "Jobs, die andere Spieler verkaufen"},
    {"Nothing is for sale right now.", "No hay nada a la venta ahora.", "Rien n'est en vente pour le moment.", "Gerade steht nichts zum Verkauf."},
    {"Sell", "Vender", "Vendre", "Verkaufen"},
    {"For sale", "En venta", "En vente", "Zu verkaufen"},
    {"For sale for %s", "En venta por %s", "En vente pour %s", "Zu verkaufen für %s"},
    {"Take off the market", "Quitar del mercado", "Retirer du marché", "Vom Markt nehmen"},
    {"Look and buy", "Ver y comprar", "Voir et acheter", "Ansehen und kaufen"},
    {"Put up for sale", "Poner a la venta", "Mettre en vente", "Zum Verkauf stellen"},
    {"Your price", "Tu precio", "Votre prix", "Dein Preis"},
    {"Sell \"%s\"?", "¿Vender \"%s\"?", "Vendre \"%s\" ?", "\"%s\" verkaufen?"},
    {"Sell \"%s\" for %s?", "¿Vender \"%s\" por %s?", "Vendre \"%s\" pour %s ?", "\"%s\" für %s verkaufen?"},
    {"Buy \"%s\" for %s?", "¿Comprar \"%s\" por %s?", "Acheter \"%s\" pour %s ?", "\"%s\" für %s kaufen?"},
    {"Buy for %s", "Comprar por %s", "Acheter pour %s", "Für %s kaufen"},
    {"Accept", "Aceptar", "Accepter", "Annehmen"},
    {"No thanks", "No, gracias", "Non merci", "Nein danke"},
    {"Pay and join", "Pagar y unirse", "Payer et rejoindre", "Zahlen und beitreten"},
    {"They pay", "Paga él", "Il paie", "Er zahlt"},
    {"Invited", "Invitado", "Invité", "Eingeladen"},
    {"Send invite", "Enviar invitación", "Envoyer l'invitation", "Einladung senden"},
    {"%s invited you. It costs you %s.", "%s te invitó. Te cuesta %s.", "%s vous a invité. Cela vous coûte %s.", "%s hat dich eingeladen. Es kostet dich %s."},
    {"You bought this job, so your first friend is free.", "Compraste este trabajo, así que tu primer amigo es gratis.", "Vous avez acheté ce métier, votre premier ami est donc gratuit.", "Du hast diesen Job gekauft, dein erster Freund ist kostenlos."},
    {"Click to load the model", "Haz clic para cargar el modelo", "Cliquez pour charger le modèle", "Klicken, um das Modell zu laden"},
    {"\"%s\" was sold to %s for %s.", "\"%s\" se vendió a %s por %s.", "\"%s\" a été vendu à %s pour %s.", "\"%s\" wurde an %s für %s verkauft."},
    {"\"%s\" is yours now.", "\"%s\" ahora es tuyo.", "\"%s\" est à vous maintenant.", "\"%s\" gehört jetzt dir."},
    {"\"%s\" was sold, so it isn't shared with you any more.", "\"%s\" se vendió, ya no se comparte contigo.", "\"%s\" a été vendu, il n'est plus partagé avec vous.", "\"%s\" wurde verkauft und ist nicht mehr mit dir geteilt."},
    {"You got %s back for \"%s\".", "Recuperaste %s por \"%s\".", "Vous avez récupéré %s pour \"%s\".", "Du hast %s für \"%s\" zurückbekommen."},
    {"Credits", "Créditos", "Crédits", "Credits"},
    {"Next payout in", "Próximo pago en", "Prochain paiement dans", "Nächste Auszahlung in"},
    {"Next payout in 00:00:00", "Próximo pago en 00:00:00", "Prochain paiement dans 00:00:00", "Nächste Auszahlung in 00:00:00"},
    {"You got %s for playing.", "Recibiste %s por jugar.", "Vous avez reçu %s pour avoir joué.", "Du hast %s fürs Spielen bekommen."},
    {"No credits this time, because you were away.", "Sin créditos esta vez, porque estabas ausente.", "Pas de crédits cette fois, car vous étiez absent.", "Diesmal keine Credits, weil du abwesend warst."},
    {"No changes", "Sin cambios", "Aucun changement", "Keine Änderungen"},
    {"Edit fee", "Tarifa de edición", "Frais de modification", "Änderungsgebühr"},
    {"Nothing has changed.", "No ha cambiado nada.", "Rien n'a changé.", "Es wurde nichts geändert."},
    {"Nothing found.", "No se encontró nada.", "Aucun résultat.", "Nichts gefunden."},
    {"Show more", "Mostrar más", "Afficher plus", "Mehr anzeigen"},
    {"New job", "Nuevo trabajo", "Nouveau métier", "Neuer Job"},
    {"%s of %s used", "%s de %s usados", "%s sur %s utilisés", "%s von %s benutzt"},
    {"You don't have a job yet. Press New job to design one.", "Aún no tienes un trabajo. Pulsa Nuevo trabajo para crear uno.", "Vous n'avez pas encore de métier. Cliquez sur Nouveau métier pour en créer un.", "Du hast noch keinen Job. Klicke auf Neuer Job, um einen zu erstellen."},
    {"Jobs friends have added you to", "Trabajos a los que te añadieron tus amigos", "Les métiers auxquels vos amis vous ont ajouté", "Jobs, zu denen dich Freunde hinzugefügt haben"},
    {"Nobody has shared a job with you yet.", "Nadie ha compartido un trabajo contigo todavía.", "Personne n'a encore partagé de métier avec vous.", "Noch niemand hat einen Job mit dir geteilt."},
    {"Jobs are still loading...", "Cargando trabajos...", "Chargement des métiers...", "Jobs werden geladen..."},
    {"Loading...", "Cargando...", "Chargement...", "Lädt..."},
    {"Become", "Usar", "Devenir", "Annehmen"},
    {"You're in this job", "Estás en este trabajo", "Vous avez ce métier", "Du hast diesen Job"},
    {"Edit", "Editar", "Modifier", "Bearbeiten"},
    {"Delete", "Borrar", "Supprimer", "Löschen"},
    {"Renew", "Renovar", "Renouveler", "Verlängern"},
    {"Active", "Activo", "Actif", "Aktiv"},
    {"Waiting for approval", "Esperando aprobación", "En attente d'approbation", "Wartet auf Freigabe"},
    {"Turned down", "Rechazado", "Refusé", "Abgelehnt"},
    {"Disabled", "Desactivado", "Désactivé", "Deaktiviert"},
    {"Run out", "Caducado", "Expiré", "Abgelaufen"},
    {"%s days left", "Quedan %s días", "%s jours restants", "Noch %s Tage"},
    {"Cancel", "Cancelar", "Annuler", "Abbrechen"},
    {"Back", "Atrás", "Retour", "Zurück"},
    {"Next", "Siguiente", "Suivant", "Weiter"},
    {"Done", "Listo", "Terminé", "Fertig"},
    {"Buy job", "Comprar trabajo", "Acheter le métier", "Job kaufen"},
    {"Save changes", "Guardar cambios", "Enregistrer", "Änderungen speichern"},
    {"1  Basics", "1  Básico", "1  Bases", "1  Grundlagen"},
    {"2  Weapons", "2  Armas", "2  Armes", "2  Waffen"},
    {"3  Look", "3  Aspecto", "3  Apparence", "3  Aussehen"},
    {"4  Crew", "4  Grupo", "4  Équipe", "4  Freunde"},
    {"5  Review", "5  Revisar", "5  Résumé", "5  Prüfen"},
    {"Name", "Nombre", "Nom", "Name"},
    {"3 to 24 characters", "De 3 a 24 caracteres", "De 3 à 24 caractères", "3 bis 24 Zeichen"},
    {"Description", "Descripción", "Description", "Beschreibung"},
    {"What does this job do?", "¿Qué hace este trabajo?", "Que fait ce métier ?", "Was macht dieser Job?"},
    {"Colour", "Color", "Couleur", "Farbe"},
    {"Perks", "Ventajas", "Avantages", "Vorteile"},
    {"Salary", "Salario", "Salaire", "Gehalt"},
    {"Starting health", "Vida inicial", "Vie de départ", "Startleben"},
    {"Starting armor", "Armadura inicial", "Armure de départ", "Startrüstung"},
    {"Speed (%)", "Velocidad (%)", "Vitesse (%)", "Tempo (%)"},
    {"Jump power (%)", "Salto (%)", "Saut (%)", "Sprungkraft (%)"},
    {"Size (%)", "Tamaño (%)", "Taille (%)", "Größe (%)"},
    {"Starting ammo per weapon", "Munición inicial por arma", "Munitions par arme", "Startmunition pro Waffe"},
    {"Gun license  (%s)", "Licencia de armas  (%s)", "Permis d'arme  (%s)", "Waffenschein  (%s)"},
    {"No fall damage  (%s)", "Sin daño por caída  (%s)", "Aucun dégât de chute  (%s)", "Kein Fallschaden  (%s)"},
    {"Gun license", "Licencia de armas", "Permis d'arme", "Waffenschein"},
    {"No fall damage", "Sin daño por caída", "Aucun dégât de chute", "Kein Fallschaden"},
    {"Free", "Gratis", "Gratuit", "Kostenlos"},
    {"Included", "Incluido", "Inclus", "Enthalten"},
    {"Weapons", "Armas", "Armes", "Waffen"},
    {"Pick up to %s. Your job spawns with these.", "Elige hasta %s. Tu trabajo aparece con ellas.", "Choisissez-en jusqu'à %s. Votre métier commence avec.", "Wähle bis zu %s. Dein Job startet damit."},
    {"Search weapons", "Buscar armas", "Rechercher une arme", "Waffen suchen"},
    {"Search models", "Buscar modelos", "Rechercher un modèle", "Modelle suchen"},
    {"Player models", "Modelos de jugador", "Modèles de joueur", "Spielermodelle"},
    {"Picking a different model replaces this one.", "Elegir otro modelo reemplaza a este.", "Choisir un autre modèle remplace celui-ci.", "Ein anderes Modell ersetzt dieses."},
    {"Paste a Workshop link to import a model", "Pega un enlace de Workshop para importar un modelo", "Collez un lien Workshop pour importer un modèle", "Workshop-Link einfügen, um ein Modell zu importieren"},
    {"Import", "Importar", "Importer", "Importieren"},
    {"Checking", "Comprobando", "Vérification", "Wird geprüft"},
    {"Downloading", "Descargando", "Téléchargement", "Lädt herunter"},
    {"Customise", "Personalizar", "Personnaliser", "Anpassen"},
    {"This model has nothing to customise.", "Este modelo no se puede personalizar.", "Ce modèle n'a rien à personnaliser.", "Dieses Modell lässt sich nicht anpassen."},
    {"Share with friends", "Compartir con amigos", "Partager avec des amis", "Mit Freunden teilen"},
    {"Up to %s friends can use this job too. Each one adds %s% to the price.", "Hasta %s amigos pueden usar este trabajo. Cada uno añade un %s% al precio.", "Jusqu'à %s amis peuvent aussi l'utiliser. Chacun ajoute %s% au prix.", "Bis zu %s Freunde können den Job auch nutzen. Jeder erhöht den Preis um %s%."},
    {"Online now", "En línea", "En ligne", "Jetzt online"},
    {"Nobody else to add right now.", "No hay nadie más para añadir.", "Personne d'autre à ajouter.", "Gerade niemand zum Hinzufügen."},
    {"Or add someone by SteamID", "O añade a alguien por SteamID", "Ou ajoutez quelqu'un par SteamID", "Oder per SteamID hinzufügen"},
    {"Add", "Añadir", "Ajouter", "Hinzufügen"},
    {"Remove", "Quitar", "Retirer", "Entfernen"},
    {"Ready to forge?", "¿Todo listo?", "Prêt à forger ?", "Bereit zum Schmieden?"},
    {"Save your changes", "Guarda tus cambios", "Enregistrez vos modifications", "Änderungen speichern"},
    {"Check everything over. You can still go back to any step.", "Revísalo todo. Aún puedes volver a cualquier paso.", "Vérifiez tout. Vous pouvez revenir à n'importe quelle étape.", "Prüfe alles. Du kannst zu jedem Schritt zurück."},
    {"Base price", "Precio base", "Prix de base", "Grundpreis"},
    {"Shared with %s", "Compartido con %s", "Partagé avec %s", "Geteilt mit %s"},
    {"Rank discount", "Descuento de rango", "Remise de rang", "Rang-Rabatt"},
    {"Job value", "Valor del trabajo", "Valeur du métier", "Wert des Jobs"},
    {"You pay", "Pagas", "Vous payez", "Du zahlst"},
    {"Total price", "Precio total", "Prix total", "Gesamtpreis"},
    {"Cost of changes", "Coste de los cambios", "Coût des modifications", "Kosten der Änderungen"},
    {"You need %s more", "Te faltan %s", "Il vous manque %s", "Dir fehlen %s"},
    {"Fix it", "Arreglar", "Corriger", "Beheben"},
    {"Unnamed job", "Trabajo sin nombre", "Métier sans nom", "Unbenannter Job"},
    {"Lasts %s days, then %s to renew.", "Dura %s días, luego renovar cuesta %s.", "Dure %s jours, puis %s pour renouveler.", "Hält %s Tage, danach %s zum Verlängern."},
    {"The job name must be 3 to 24 characters.", "El nombre debe tener de 3 a 24 caracteres.", "Le nom doit faire de 3 à 24 caractères.", "Der Name muss 3 bis 24 Zeichen haben."},
    {"Pick at least one player model.", "Elige al menos un modelo.", "Choisissez au moins un modèle.", "Wähle mindestens ein Modell."},
    {"You need %s but have %s.", "Necesitas %s pero tienes %s.", "Il faut %s mais vous avez %s.", "Du brauchst %s, hast aber %s."},
    {"There's already a job called \"%s\".", "Ya existe un trabajo llamado \"%s\".", "Un métier s'appelle déjà \"%s\".", "Es gibt schon einen Job namens \"%s\"."},
    {"You already own the maximum of %s jobs.", "Ya tienes el máximo de %s trabajos.", "Vous avez déjà le maximum de %s métiers.", "Du besitzt schon das Maximum von %s Jobs."},
    {"\"%s\" is ready. Find it in the F4 menu.", "\"%s\" está listo. Búscalo en el menú F4.", "\"%s\" est prêt. Trouvez-le dans le menu F4.", "\"%s\" ist fertig. Du findest ihn im F4-Menü."},
    {"\"%s\" renewed.", "\"%s\" renovado.", "\"%s\" renouvelé.", "\"%s\" verlängert."},
    {"\"%s\" has run out. Renew it to keep using it.", "\"%s\" ha caducado. Renuévalo para seguir usándolo.", "\"%s\" a expiré. Renouvelez-le pour continuer.", "\"%s\" ist abgelaufen. Verlängere ihn, um ihn weiter zu nutzen."},
    {"\"%s\" runs out in %s days.", "\"%s\" caduca en %s días.", "\"%s\" expire dans %s jours.", "\"%s\" läuft in %s Tagen ab."},
    {"\"%s\" is now available.", "\"%s\" ya está disponible.", "\"%s\" est maintenant disponible.", "\"%s\" ist jetzt verfügbar."},
    {"\"%s\" was disabled by an admin.", "Un admin desactivó \"%s\".", "\"%s\" a été désactivé par un admin.", "\"%s\" wurde von einem Admin deaktiviert."},
    {"Sent to the admins for approval.", "Enviado a los admins para aprobación.", "Envoyé aux admins pour approbation.", "Zur Freigabe an die Admins geschickt."},
    {"Changes saved. A new look shows straight away, the rest when you next spawn.", "Cambios guardados. El aspecto cambia ya, el resto al reaparecer.", "Modifications enregistrées. L'apparence change tout de suite, le reste à la prochaine apparition.", "Gespeichert. Das Aussehen ändert sich sofort, der Rest beim nächsten Spawn."},
    {"Job deleted.", "Trabajo borrado.", "Métier supprimé.", "Job gelöscht."},
    {"Go back to the job NPC first.", "Vuelve primero al NPC de trabajos.", "Retournez d'abord au PNJ des métiers.", "Geh zuerst zurück zum Job-NPC."},
    {"Find the job NPC to design your own job.", "Busca al NPC de trabajos para crear el tuyo.", "Trouvez le PNJ des métiers pour créer le vôtre.", "Finde den Job-NPC, um deinen eigenen Job zu erstellen."},
    {"There are no player models in that addon.", "Ese addon no tiene modelos de jugador.", "Cet addon ne contient aucun modèle de joueur.", "Dieses Addon enthält keine Spielermodelle."},
    {"Delete \"%s\"?", "¿Borrar \"%s\"?", "Supprimer \"%s\" ?", "\"%s\" löschen?"},
    {"Renew \"%s\"?", "¿Renovar \"%s\"?", "Renouveler \"%s\" ?", "\"%s\" verlängern?"},
    {"There is no refund. This can't be undone.", "No hay reembolso. No se puede deshacer.", "Aucun remboursement. C'est définitif.", "Es gibt keine Erstattung. Das ist endgültig."},
}

for i, lang in ipairs({{"es", "Español"}, {"fr", "Français"}, {"de", "Deutsch"}}) do
    local text = {}
    for _, row in ipairs(rows) do text[row[1]] = row[i + 1] end
    JF.AddLanguage(lang[1], lang[2], text)
end
