#!/usr/bin/env python3
"""Classeur Excel CONFIDENTIEL des comptes des agents (Direction, 25/11/2026).

Lit livraison/agents/comptes-agents.json (écrit par apps/poste/tool/preparer_agents.dart : identifiant et mot de passe provisoire en clair), écrit
livraison/agents/Comptes-agents-CONFIDENTIEL.xlsx puis SUPPRIME le JSON en clair. Tout est hors git (livraison/ est ignoré). Aucune valeur n'est affichée.
Usage : python tools/baguidi/classeur-comptes-agents.py [dossier]   (défaut : livraison/agents)
"""
import json, os, sys
from openpyxl import Workbook
from openpyxl.styles import Alignment, Font, PatternFill, Border, Side
from openpyxl.worksheet.properties import PageSetupProperties

dossier = sys.argv[1] if len(sys.argv) > 1 else os.path.join('livraison', 'agents')
src = os.path.join(dossier, 'comptes-agents.json')
rows = json.load(open(src, encoding='utf-8'))

LIBELLES = {
    'direction': 'Direction', 'rh': 'Ressources humaines', 'comptable': 'Comptable', 'medecin': 'Médecin', 'responsable_assurance': 'Responsable assurance',
    'laborantin': 'Laboratoire', 'infirmier': 'Infirmier', 'responsable_radiologie': 'Responsable radiologie', 'caissier': 'Caissier', 'reception': 'Accueil',
    'stock': 'Gestionnaire de stock', 'sage_femme': 'Sage-femme', 'admin': 'Administrateur',
}
wb = Workbook()
ws = wb.active
ws.title = 'Comptes'
ws.append(['Comptes système des agents — CONFIDENTIEL : remettre à chaque agent son seul identifiant et son mot de passe provisoire, puis détruire ce classeur'])
ws.merge_cells('A1:G1')
ws['A1'].font = Font(bold=True, color='FFFFFF', size=12)
ws['A1'].fill = PatternFill('solid', fgColor='9B1C1C')
ws['A1'].alignment = Alignment(wrap_text=True, vertical='center')
ws.row_dimensions[1].height = 34
ws.append(['Le mot de passe est PROVISOIRE : le logiciel oblige l’agent à en choisir un nouveau à sa première connexion (12 caractères, majuscule, minuscule, chiffre et caractère spécial).'])
ws.merge_cells('A2:G2')
ws['A2'].alignment = Alignment(wrap_text=True, vertical='center')
ws.row_dimensions[2].height = 30
tete = ['N°', 'Agent', 'Poste', 'Service', 'Rôle dans le logiciel', 'Identifiant', 'Mot de passe provisoire']
ws.append(tete)
fine = Side(style='thin', color='BBBBBB')
for c in ws[3]:
    c.font = Font(bold=True, color='FFFFFF')
    c.fill = PatternFill('solid', fgColor='1F3A5F')
    c.alignment = Alignment(horizontal='center', vertical='center', wrap_text=True)
    c.border = Border(top=fine, bottom=fine, left=fine, right=fine)
for r in rows:
    ws.append([r['n'], r['nomComplet'], r['poste'], r['service'], LIBELLES.get(r['role'], r['role']), r['identifiant'], r['motDePasse']])
for row in ws.iter_rows(min_row=4, max_row=3 + len(rows)):
    for c in row:
        c.border = Border(top=fine, bottom=fine, left=fine, right=fine)
        c.alignment = Alignment(vertical='center', wrap_text=True)
    row[5].font = Font(name='Consolas')
    row[6].font = Font(name='Consolas', bold=True)
for col, w in zip('ABCDEFG', [5, 28, 30, 24, 24, 26, 24]):
    ws.column_dimensions[col].width = w
ws.freeze_panes = 'A4'
ws.page_setup.orientation = 'landscape'
ws.sheet_properties.pageSetUpPr = PageSetupProperties(fitToPage=True)
ws.page_setup.fitToWidth = 1
ws.page_setup.fitToHeight = 0
sortie = os.path.join(dossier, 'Comptes-agents-CONFIDENTIEL.xlsx')
wb.save(sortie)
os.remove(src)
print('classeur écrit : ' + sortie + ' (' + str(len(rows)) + ' comptes) ; JSON en clair supprimé')
