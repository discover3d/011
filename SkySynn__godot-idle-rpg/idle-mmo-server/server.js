const express = require('express');
const sqlite3 = require('sqlite3').verbose();
const bcrypt = require('bcrypt');
const fs = require('fs');
const { v4: uuidv4 } = require('uuid');

const app = express();
const port = process.env.PORT || 3000;

app.use(express.json());
app.use(express.urlencoded({ extended: true }));
app.use((req, res, next) => {
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    next();
});

// Liste des métiers
const GATHERING_PROFESSIONS = ['herboriste', 'paysan', 'bûcheron', 'mineur', 'pêcheur', 'chasseur'];
const CRAFTING_PROFESSIONS = ['cuisinier', 'fabricant d\'armure', 'fabricant d\'arme', 'alchimiste'];

// Connexion à SQLite avec encodage UTF-8
const db = new sqlite3.Database('rpg.db', sqlite3.OPEN_READWRITE | sqlite3.OPEN_CREATE, (err) => {
    if (err) {
        console.error('Erreur SQLite:', err.message);
        return;
    }
    console.log('Connecté à SQLite');

    // Sérialise les opérations pour garantir l'ordre
    db.serialize(() => {
        // Crée table users
        db.run(`
            CREATE TABLE IF NOT EXISTS users (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                email TEXT UNIQUE,
                password TEXT,
                createdAt TEXT
            )
        `);

        // Crée table characters
        db.run(`
            CREATE TABLE IF NOT EXISTS characters (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                userId INTEGER,
                name TEXT,
                class TEXT,
                inventory TEXT DEFAULT '{}',
                xp INTEGER DEFAULT 0,
                level INTEGER DEFAULT 1,
                zone TEXT DEFAULT '{}',
                gold INTEGER DEFAULT 0,
                gems INTEGER DEFAULT 0,
                gathering_professions TEXT DEFAULT '{}',
                crafting_professions TEXT DEFAULT '{}',
                createdAt TEXT,
                FOREIGN KEY(userId) REFERENCES users(id)
            )
        `);

        // Crée table sessions
        db.run(`
            CREATE TABLE IF NOT EXISTS sessions (
                sessionId TEXT PRIMARY KEY,
                userId INTEGER,
                lastHeartbeat TEXT,
                FOREIGN KEY(userId) REFERENCES users(id)
            )
        `);

        // Crée table resources
        db.run(`
            CREATE TABLE IF NOT EXISTS resources (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT UNIQUE,
                gathering_profession TEXT,
                level_required INTEGER,
                zones TEXT
            )
        `);

        // Crée table zones
        db.run(`
            CREATE TABLE IF NOT EXISTS zones (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT UNIQUE
            )
        `);

        // Crée table gather_queue
        db.run(`
            CREATE TABLE IF NOT EXISTS gather_queue (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                characterId INTEGER,
                resourceId INTEGER,
                startTime TEXT,
                FOREIGN KEY(characterId) REFERENCES characters(id),
                FOREIGN KEY(resourceId) REFERENCES resources(id)
            )
        `);

        // Crée table gather_cooldown
        db.run(`
            CREATE TABLE IF NOT EXISTS gather_cooldown (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                characterId INTEGER,
                resourceId INTEGER,
                lastGatherTime TEXT,
                FOREIGN KEY(characterId) REFERENCES characters(id),
                FOREIGN KEY(resourceId) REFERENCES resources(id)
            )
        `);

        // Insère zones initiales
        const zones = ['Forêt', 'Village', 'Montagne'];
        zones.forEach(zone => {
            db.run(`INSERT OR IGNORE INTO zones (name) VALUES (?)`, [zone], (err) => {
                if (err) console.error(`Erreur insertion zone ${zone}:`, err.message);
                else console.log(`Zone ${zone} insérée ou ignorée`);
            });
        });

        // Insère ressources initiales uniquement si elles n'existent pas
        const resources = [
            { name: 'Herbe', gathering_profession: 'herboriste', level_required: 1, zones: JSON.stringify(['Forêt']) },
            { name: 'Céréale', gathering_profession: 'paysan', level_required: 1, zones: JSON.stringify(['Village']) },
            { name: 'Bois', gathering_profession: 'bûcheron', level_required: 2, zones: JSON.stringify(['Forêt', 'Village']) },
            { name: 'Minerai', gathering_profession: 'mineur', level_required: 5, zones: JSON.stringify(['Montagne']) },
            { name: 'Poisson', gathering_profession: 'pêcheur', level_required: 3, zones: JSON.stringify(['Village']) },
            { name: 'Gibier', gathering_profession: 'chasseur', level_required: 4, zones: JSON.stringify(['Forêt', 'Montagne']) }
        ];
        resources.forEach(r => {
            db.get(`SELECT id FROM resources WHERE name = ?`, [r.name], (err, row) => {
                if (err) {
                    console.error(`Erreur vérification ressource ${r.name}:`, err.message);
                    return;
                }
                if (!row) {
                    db.run(`
                        INSERT INTO resources (name, gathering_profession, level_required, zones)
                        VALUES (?, ?, ?, ?)
                    `, [r.name, r.gathering_profession, r.level_required, r.zones], (err) => {
                        if (err) {
                            console.error(`Erreur insertion ressource ${r.name}:`, err.message);
                        } else {
                            console.log(`Ressource ${r.name} insérée`);
                        }
                    });
                } else {
                    console.log(`Ressource ${r.name} existe déjà, ignorée`);
                }
            });
        });

        // Vérifie les ressources insérées
        db.all('SELECT * FROM resources', (err, rows) => {
            if (err) {
                console.error('Erreur vérification ressources:', err.message);
            } else {
                console.log('Ressources dans la base:', rows);
            }
        });
    });
});

// Fonction pour logger
function logEvent(message) {
    const timestamp = new Date().toISOString();
    const logMessage = `[${timestamp}] ${message}\n`;
    console.log(logMessage);
    fs.appendFile('server.log', logMessage, 'utf8', (err) => {
        if (err) console.error('Erreur écriture log:', err);
    });
}

// Nettoie les sessions inactives
function cleanupInactiveSessions() {
    const timeout = new Date(Date.now() - 10 * 1000).toISOString();
    db.run('DELETE FROM sessions WHERE lastHeartbeat < ?', [timeout], (err) => {
        if (err) {
            logEvent(`Erreur nettoyage sessions: ${err.message}`);
        }
    });
}
setInterval(cleanupInactiveSessions, 5000);

// Traite la file d'attente de récolte
function processGatherQueue() {
    const now = new Date().toISOString();
    db.all(`
        SELECT gq.characterId, gq.resourceId, c.gathering_professions, c.inventory, r.name, r.gathering_profession, r.level_required
        FROM gather_queue gq
        JOIN characters c ON gq.characterId = c.id
        JOIN resources r ON gq.resourceId = r.id
    `, (err, rows) => {
        if (err) {
            logEvent(`Erreur traitement file d'attente: ${err.message}`);
            return;
        }
        rows.forEach(row => {
            const characterId = row.characterId;
            const resourceId = row.resourceId;
            const gathering_professions = JSON.parse(row.gathering_professions || '{}');
            const inventory = JSON.parse(row.inventory || '{}');
            const profession = row.gathering_profession;
            const level_required = row.level_required;
            const resource_name = row.name;

            const profession_data = gathering_professions[profession] || { level: 1, xp: 0 };
            if (profession_data.level < level_required) {
                logEvent(`Récolte échouée pour personnage ${characterId}: Niveau ${profession_data.level} insuffisant pour ${resource_name}`);
                return;
            }

            // Vérifie le cooldown
            db.get(`
                SELECT lastGatherTime FROM gather_cooldown
                WHERE characterId = ? AND resourceId = ?
            `, [characterId, resourceId], (err, cooldown) => {
                if (err) {
                    logEvent(`Erreur vérification cooldown pour personnage ${characterId}: ${err.message}`);
                    return;
                }
                const lastGather = cooldown ? new Date(cooldown.lastGatherTime) : new Date(0);
                const nowDate = new Date();
                if ((nowDate - lastGather) < 5000) { // Cooldown de 5 secondes
                    return;
                }

                // Ajoute la ressource (+1 ou +2)
                const quantity = Math.random() < 0.5 ? 1 : 2;
                inventory[resource_name] = (inventory[resource_name] || 0) + quantity;

                // Ajoute XP (+10 par récolte)
                profession_data.xp = (profession_data.xp || 0) + 10;
                profession_data.level = Math.floor(profession_data.xp / 100) + 1;
                gathering_professions[profession] = profession_data;

                // Met à jour l’inventaire et les métiers
                db.run(`
                    UPDATE characters
                    SET inventory = ?, gathering_professions = ?
                    WHERE id = ?
                `, [JSON.stringify(inventory), JSON.stringify(gathering_professions), characterId], (err) => {
                    if (err) {
                        logEvent(`Erreur mise à jour personnage ${characterId}: ${err.message}`);
                        return;
                    }
                    // Met à jour le cooldown
                    db.run(`
                        INSERT OR REPLACE INTO gather_cooldown (characterId, resourceId, lastGatherTime)
                        VALUES (?, ?, ?)
                    `, [characterId, resourceId, now], (err) => {
                        if (err) {
                            logEvent(`Erreur mise à jour cooldown pour personnage ${characterId}: ${err.message}`);
                        }
                        logEvent(`Récolte réussie pour personnage ${characterId}: ${resource_name} (+${quantity}), métier ${profession} niveau ${profession_data.level}, XP ${profession_data.xp % 100}/100`);
                    });
                });
            });
        });
    });
}
setInterval(processGatherQueue, 5000); // Traite la queue toutes les 5 secondes

// Inscription
app.post('/register', async (req, res) => {
    const { email, password } = req.body;
    if (!email || !password) {
        return res.status(400).json({ error: 'Email et mot de passe requis' });
    }

    try {
        db.get('SELECT email FROM users WHERE email = ?', [email], async (err, row) => {
            if (err) {
                logEvent(`Erreur inscription ${email}: ${err.message}`);
                return res.status(500).json({ error: 'Erreur serveur' });
            }
            if (row) {
                logEvent(`Inscription échouée ${email}: Email déjà utilisé`);
                return res.status(400).json({ error: 'Email déjà utilisé' });
            }

            const hashedPassword = await bcrypt.hash(password, 10);
            db.run(
                'INSERT INTO users (email, password, createdAt) VALUES (?, ?, ?)',
                [email, hashedPassword, new Date().toISOString()],
                function(err) {
                    if (err) {
                        logEvent(`Erreur inscription ${email}: ${err.message}`);
                        return res.status(500).json({ error: 'Erreur inscription' });
                    }
                    logEvent(`Inscription réussie: ${email}`);
                    res.status(201).json({ message: 'Inscription réussie' });
                }
            );
        });
    } catch (error) {
        logEvent(`Erreur inscription ${email}: ${error.message}`);
        res.status(500).json({ error: 'Erreur serveur' });
    }
});

// Connexion
app.post('/login', async (req, res) => {
    const { email, password } = req.body;
    if (!email || !password) {
        return res.status(400).json({ error: 'Email et mot de passe requis' });
    }

    try {
        db.get('SELECT * FROM users WHERE email = ?', [email], async (err, user) => {
            if (err) {
                logEvent(`Erreur connexion ${email}: ${err.message}`);
                return res.status(500).json({ error: 'Erreur serveur' });
            }
            if (!user) {
                logEvent(`Connexion échouée ${email}: Email incorrect`);
                return res.status(401).json({ error: 'Email ou mot de passe incorrect' });
            }

            const isValid = await bcrypt.compare(password, user.password);
            if (!isValid) {
                logEvent(`Connexion échouée ${email}: Mot de passe incorrect`);
                return res.status(401).json({ error: 'Email ou mot de passe incorrect' });
            }

            const sessionId = uuidv4();
            db.run(
                'INSERT INTO sessions (sessionId, userId, lastHeartbeat) VALUES (?, ?, ?)',
                [sessionId, user.id, new Date().toISOString()],
                (err) => {
                    if (err) {
                        logEvent(`Erreur création session ${email}: ${err.message}`);
                        return res.status(500).json({ error: 'Erreur serveur' });
                    }
                    logEvent(`Connexion réussie: ${email}, sessionId: ${sessionId}`);
                    res.json({
                        email: user.email,
                        id: user.id,
                        sessionId: sessionId,
                        xp: 0,
                        level: 1
                    });
                }
            );
        });
    } catch (error) {
        logEvent(`Erreur connexion ${email}: ${error.message}`);
        res.status(500).json({ error: 'Erreur serveur' });
    }
});

// Heartbeat
app.post('/heartbeat', (req, res) => {
    const { sessionId } = req.body;
    if (!sessionId) {
        return res.status(400).json({ error: 'sessionId requis' });
    }

    db.run(
        'UPDATE sessions SET lastHeartbeat = ? WHERE sessionId = ?',
        [new Date().toISOString(), sessionId],
        function(err) {
            if (err) {
                logEvent(`Erreur heartbeat session ${sessionId}: ${err.message}`);
                return res.status(500).json({ error: 'Erreur serveur' });
            }
            if (this.changes === 0) {
                logEvent(`Heartbeat échoué: session ${sessionId} non trouvée`);
                return res.status(404).json({ error: 'Session non trouvée' });
            }
            logEvent(`Heartbeat reçu: ${sessionId}`);
            res.json({ message: 'Heartbeat reçu' });
        }
    );
});

// Compteur de joueurs connectés
app.get('/playerCount', (req, res) => {
    db.get('SELECT COUNT(*) as count FROM sessions', (err, row) => {
        if (err) {
            logEvent(`Erreur playerCount: ${err.message}`);
            return res.status(500).json({ error: 'Erreur serveur' });
        }
        logEvent(`Requête playerCount: ${row.count} joueurs`);
        res.json({ playerCount: row.count });
    });
});

// Mettre à jour la zone du personnage
app.post('/updateZone', (req, res) => {
    const { characterId, zone } = req.body;
    if (!characterId || !zone || !zone.name) {
        return res.status(400).json({ error: 'characterId et zone.name requis' });
    }

    db.get('SELECT name FROM zones WHERE name = ?', [zone.name], (err, row) => {
        if (err) {
            logEvent(`Erreur vérification zone ${zone.name}: ${err.message}`);
            return res.status(500).json({ error: 'Erreur serveur' });
        }
        if (!row) {
            logEvent(`Zone ${zone.name} non trouvée`);
            return res.status(404).json({ error: 'Zone non trouvée' });
        }

        db.run(
            'UPDATE characters SET zone = ? WHERE id = ?',
            [JSON.stringify(zone), characterId],
            function(err) {
                if (err) {
                    logEvent(`Erreur mise à jour zone pour personnage ${characterId}: ${err.message}`);
                    return res.status(500).json({ error: 'Erreur serveur' });
                }
                if (this.changes === 0) {
                    logEvent(`Mise à jour zone échouée: personnage ${characterId} non trouvé`);
                    return res.status(404).json({ error: 'Personnage non trouvé' });
                }
                logEvent(`Zone mise à jour pour personnage ${characterId}: ${JSON.stringify(zone)}`);
                res.json({ message: 'Zone mise à jour' });
            }
        );
    });
});

// Lister zones
app.get('/zones', (req, res) => {
    db.all('SELECT name FROM zones', (err, rows) => {
        if (err) {
            logEvent(`Erreur récupération zones: ${err.message}`);
            return res.status(500).json({ error: 'Erreur serveur' });
        }
        logEvent(`Zones récupérées: ${rows.map(r => r.name).join(', ')}`);
        res.json(rows.map(r => r.name));
    });
});

// Lister personnages (inclut zone, gold, gems, professions)
app.get('/characters/:email', (req, res) => {
    const { email } = req.params;
    db.all(`
        SELECT c.id, c.name, c.class, c.inventory, c.xp, c.level, c.zone, c.gold, c.gems, c.gathering_professions, c.crafting_professions
        FROM characters c
        JOIN users u ON c.userId = u.id
        WHERE u.email = ?
    `, [email], (err, rows) => {
        if (err) {
            logEvent(`Erreur liste personnages ${email}: ${err.message}`);
            return res.status(500).json({ error: 'Erreur serveur' });
        }
        logEvent(`Liste personnages récupérée: ${email}`);
        res.json(rows.map(row => ({
            ...row,
            inventory: JSON.parse(row.inventory || '{}'),
            zone: JSON.parse(row.zone || '{}'),
            gathering_professions: JSON.parse(row.gathering_professions || '{}'),
            crafting_professions: JSON.parse(row.crafting_professions || '{}')
        })));
    });
});

// Créer personnage
app.post('/character', async (req, res) => {
    const { userEmail, name, class: characterClass } = req.body;
    if (!userEmail || !name || !characterClass) {
        return res.status(400).json({ error: 'Email utilisateur, nom et classe requis' });
    }

    try {
        db.get('SELECT id FROM users WHERE email = ?', [userEmail], (err, user) => {
            if (err) {
                logEvent(`Erreur création personnage ${name} (${characterClass}) pour ${userEmail}: ${err.message}`);
                return res.status(500).json({ error: 'Erreur serveur' });
            }
            if (!user) {
                logEvent(`Erreur création personnage ${name} (${characterClass}) pour ${userEmail}: Utilisateur non trouvé`);
                return res.status(404).json({ error: 'Utilisateur non trouvé' });
            }

            // Initialise tous les métiers au niveau 1 avec 0 XP
            const gathering_professions = {};
            const crafting_professions = {};
            GATHERING_PROFESSIONS.forEach(p => gathering_professions[p] = { level: 1, xp: 0 });
            CRAFTING_PROFESSIONS.forEach(p => crafting_professions[p] = { level: 1, xp: 0 });

            db.run(
                'INSERT INTO characters (userId, name, class, inventory, zone, gold, gems, gathering_professions, crafting_professions, createdAt) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                [user.id, name, characterClass, '{}', '{}', 0, 0, JSON.stringify(gathering_professions), JSON.stringify(crafting_professions), new Date().toISOString()],
                (err) => {
                    if (err) {
                        logEvent(`Erreur création personnage ${name} (${characterClass}) pour ${userEmail}: ${err.message}`);
                        return res.status(500).json({ error: 'Erreur création personnage' });
                    }
                    logEvent(`Personnage créé: ${name} (${characterClass}) pour ${userEmail}`);
                    res.status(201).json({ message: 'Personnage créé' });
                }
            );
        });
    } catch (error) {
        logEvent(`Erreur création personnage ${name} (${characterClass}) pour ${userEmail}: ${error.message}`);
        res.status(500).json({ error: 'Erreur serveur' });
    }
});

// Mettre à jour les métiers
app.post('/character/:id/professions', async (req, res) => {
    const { id } = req.params;
    const { gathering_professions, crafting_professions } = req.body;
    if (!gathering_professions || !crafting_professions) {
        return res.status(400).json({ error: 'Métiers de récolte et de craft requis' });
    }

    try {
        db.run(
            'UPDATE characters SET gathering_professions = ?, crafting_professions = ? WHERE id = ?',
            [JSON.stringify(gathering_professions), JSON.stringify(crafting_professions), id],
            function(err) {
                if (err) {
                    logEvent(`Erreur mise à jour métiers pour personnage ${id}: ${err.message}`);
                    return res.status(500).json({ error: 'Erreur mise à jour' });
                }
                if (this.changes === 0) {
                    logEvent(`Mise à jour métiers échouée: personnage ${id} non trouvé`);
                    return res.status(404).json({ error: 'Personnage non trouvé' });
                }
                logEvent(`Métiers mis à jour pour personnage ${id}: Récolte=${JSON.stringify(gathering_professions)}, Craft=${JSON.stringify(crafting_professions)}`);
                res.json({ message: 'Métiers mis à jour', gathering_professions, crafting_professions });
            }
        );
    } catch (error) {
        logEvent(`Erreur mise à jour métiers pour personnage ${id}: ${error.message}`);
        res.status(500).json({ error: 'Erreur serveur' });
    }
});

// Récupérer les ressources par zone
app.get('/resources/:zone', (req, res) => {
    const { zone } = req.params;
    const normalizedZone = decodeURIComponent(zone); // Décoder les caractères spéciaux
    db.all(`
        SELECT id, name, gathering_profession, level_required, zones
        FROM resources
        WHERE zones LIKE ?
    `, [`%${normalizedZone}%`], (err, rows) => {
        if (err) {
            logEvent(`Erreur récupération ressources pour zone ${normalizedZone}: ${err.message}`);
            return res.status(500).json({ error: 'Erreur serveur' });
        }
        logEvent(`Ressources récupérées pour zone ${normalizedZone}: ${rows.length} trouvées`);
        res.json({ message: 'Ressources récupérées', resources: rows });
    });
});

// Ajouter à la file d'attente de récolte
app.post('/character/:id/start-gather', async (req, res) => {
    const { id } = req.params;
    const { resource_id } = req.body;
    if (!resource_id) {
        return res.status(400).json({ error: 'ID de ressource requis' });
    }

    try {
        db.get('SELECT * FROM characters WHERE id = ?', [id], (err, character) => {
            if (err) {
                logEvent(`Erreur récupération personnage ${id}: ${err.message}`);
                return res.status(500).json({ error: 'Erreur serveur' });
            }
            if (!character) {
                logEvent(`Personnage ${id} non trouvé`);
                return res.status(404).json({ error: 'Personnage non trouvé' });
            }

            db.get('SELECT * FROM resources WHERE id = ?', [resource_id], (err, resource) => {
                if (err) {
                    logEvent(`Erreur récupération ressource ${resource_id}: ${err.message}`);
                    return res.status(500).json({ error: 'Erreur serveur' });
                }
                if (!resource) {
                    logEvent(`Ressource ${resource_id} non trouvée`);
                    return res.status(404).json({ error: 'Ressource non trouvée' });
                }

                // Vérifie le niveau de métier requis
                const gathering_professions = JSON.parse(character.gathering_professions || '{}');
                const profession_data = gathering_professions[resource.gathering_profession] || { level: 1, xp: 0 };
                if (profession_data.level < resource.level_required) {
                    logEvent(`Niveau insuffisant pour personnage ${id}: Niveau ${profession_data.level} pour ${resource.gathering_profession}, requis ${resource.level_required}`);
                    return res.status(403).json({ error: `Niveau ${resource.gathering_profession} insuffisant (requis: ${resource.level_required})` });
                }

                // Supprime toute récolte en cours pour ce personnage
                db.run(`
                    DELETE FROM gather_queue
                    WHERE characterId = ?
                `, [id], (err) => {
                    if (err) {
                        logEvent(`Erreur suppression récolte en cours pour personnage ${id}: ${err.message}`);
                        return res.status(500).json({ error: 'Erreur serveur' });
                    }

                    // Ajoute à la queue
                    db.run(`
                        INSERT INTO gather_queue (characterId, resourceId, startTime)
                        VALUES (?, ?, ?)
                    `, [id, resource_id, new Date().toISOString()], (err) => {
                        if (err) {
                            logEvent(`Erreur ajout à la queue pour personnage ${id}: ${err.message}`);
                            return res.status(500).json({ error: 'Erreur serveur' });
                        }
                        logEvent(`Personnage ${id} ajouté à la queue pour ressource ${resource_id}, récolte précédente annulée`);
                        res.json({ message: 'Récolte précédente annulée, ajouté à la file d\'attente de récolte' });
                    });
                });
            });
        });
    } catch (error) {
        logEvent(`Erreur démarrage récolte pour personnage ${id}: ${error.message}`);
        res.status(500).json({ error: 'Erreur serveur' });
    }
});

// Arrêter la récolte
app.post('/character/:id/stop-gather', async (req, res) => {
    const { id } = req.params;
    const { resource_id } = req.body;
    if (!resource_id) {
        return res.status(400).json({ error: 'ID de ressource requis' });
    }

    try {
        db.run(`
            DELETE FROM gather_queue
            WHERE characterId = ? AND resourceId = ?
        `, [id, resource_id], function(err) {
            if (err) {
                logEvent(`Erreur arrêt récolte pour personnage ${id}: ${err.message}`);
                return res.status(500).json({ error: 'Erreur serveur' });
            }
            if (this.changes === 0) {
                logEvent(`Personnage ${id} n\'était pas en train de récolter ressource ${resource_id}`);
                return res.status(404).json({ error: 'Non trouvé dans la file d\'attente' });
            }
            logEvent(`Personnage ${id} arrêté pour ressource ${resource_id}`);
            res.json({ message: 'Récolte arrêtée' });
        });
    } catch (error) {
        logEvent(`Erreur arrêt récolte pour personnage ${id}: ${error.message}`);
        res.status(500).json({ error: 'Erreur serveur' });
    }
});

app.listen(port, () => {
    console.log(`Serveur sur http://localhost:${port}`);
});