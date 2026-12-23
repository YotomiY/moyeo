// Réglages d'affichage gardés dans ce navigateur : ils ne concernent pas le compte.

export function lireReglage(cle, defaut) {
  try {
    const brut = localStorage.getItem(`moyeo-${cle}`);
    return brut == null ? defaut : JSON.parse(brut);
  } catch {
    return defaut;
  }
}

export function ecrireReglage(cle, valeur) {
  try {
    localStorage.setItem(`moyeo-${cle}`, JSON.stringify(valeur));
  } catch {
    /* stockage désactivé */
  }
}
