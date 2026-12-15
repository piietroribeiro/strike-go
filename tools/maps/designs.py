"""Desenho dos mapas (gera assets/maps/<id>.json). Depois rode check_maps.py.

Uso: python tools/maps/designs.py            grava os json
     python tools/maps/designs.py preview DIR  so gera previas com grade (para desenhar)

Cada mapa tem tres rotas (longa, meio e curta), estrangulamentos (portas), conectores entre as rotas,
spawn da policia mais perto dos sites que o dos terroristas, e contorno irregular com paredes em diagonal.
Orientacao fixa (a IA conta com ela): policia (D) em cima, terroristas (T) embaixo, A a esquerda, B a direita.
Coordenadas em tiles (1 tile = 2 m). Legenda em canvas.py / map_data.gd.
"""
import json
import os
import sys

from canvas import Canvas, preview

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "maps")


def save(d):
    os.makedirs(OUT, exist_ok=True)
    json.dump(d, open(os.path.join(OUT, d["id"] + ".json"), "w", encoding="utf8"), indent=1, ensure_ascii=False)
    print("gravado", d["id"], "%dx%d" % (len(d["layout"][0]), len(d["layout"])))


# ====================================================================== VILA (deserto)
def vila_layout():
    c = Canvas(48, 40)
    # --- spawn da policia e praca CT
    c.poly([(19, 1), (28, 1), (29, 4), (28, 7), (19, 7), (18, 4)])
    c.poly([(19, 6), (28, 6), (27, 10), (20, 10)])
    # --- site A (canto de cima a esquerda): patio irregular
    c.poly([(2, 4), (5, 2), (13, 2), (15, 6), (14, 11), (11, 13), (4, 13), (2, 11)])
    c.fill(8, 7, 9, 7)                        # muro baixo no meio do A (angulo extra)
    c.rect(14, 3, 18, 5)                      # rua CT -> A
    # --- A longo: rua comprida a esquerda, portoes, area de fora e descida para os TR
    c.rect(2, 13, 8, 21)
    c.rect(9, 15, 11, 18)                     # casinha azul (canto no longo)
    c.rect(5, 22, 6, 23)                      # portoes do longo (2 tiles)
    c.poly([(2, 24), (11, 24), (12, 29), (3, 29)])  # fora do longo
    c.lane([(10, 27), (16, 32)], 3.2)        # descida diagonal
    c.rect(15, 31, 23, 34)                    # rua de baixo
    # --- spawn TR
    c.poly([(23, 31), (33, 30), (36, 33), (36, 38), (22, 38), (21, 34)])
    # --- meio: beco do TR, meio de baixo, meio de cima, portas do meio
    c.rect(26, 26, 28, 31)
    c.poly([(22, 18), (31, 18), (30, 23), (28, 26), (23, 26), (21, 22)])
    c.rect(21, 13, 27, 17)
    c.rect(23, 10, 24, 12)                    # portas do meio
    # --- passarela (A curto): diagonal do meio de cima ate o A
    c.lane([(21, 15), (17, 13), (14, 10)], 2.3)
    # --- B: tuneis (sinuosos) do spawn TR ate o B
    c.rect(36, 33, 39, 35)
    c.lane([(38, 34), (40, 29), (40, 23)], 2.4)
    c.poly([(37, 21), (43, 21), (43, 27), (38, 27)])  # sala dos tuneis
    c.lane([(40, 21), (37, 17), (38, 13)], 2.4)
    # conector meio -> tuneis
    c.lane([(30, 21), (34, 20), (38, 22)], 2.2)
    # --- site B (canto de cima a direita) e portas do B (vindo da praca CT)
    c.poly([(33, 3), (37, 2), (46, 2), (46, 9), (42, 13), (36, 13), (33, 10)])
    c.fill(40, 5, 41, 6)                      # casinha no meio do B
    c.rect(28, 7, 32, 8)
    # --- coberturas
    c.zone(20, 2, 27, 4, "D")
    c.zone(25, 34, 33, 37, "T")
    c.zone(3, 3, 13, 11, "A")
    c.zone(34, 3, 45, 11, "B")
    c.put([(6, 5), (7, 5), (10, 8), (4, 10), (12, 4), (8, 11)])        # A
    c.put([(4, 17), (5, 17)], "v")                                    # carro no longo
    c.put([(3, 25), (10, 25), (7, 28)])                               # fora do longo
    c.put([(25, 21), (22, 24), (29, 23), (26, 14)])                   # meio
    c.put([(37, 5), (38, 5), (43, 8), (39, 10), (44, 4), (35, 9)])     # B
    c.put([(41, 24)])                                                 # tuneis
    c.put([(24, 33), (34, 37), (17, 33)])                             # spawn TR / rua de baixo
    c.put([(21, 8), (26, 8)])                                         # praca CT
    return c.finish()


# ====================================================================== MEDINA (cidade caiada, mercado)
def medina_layout():
    c = Canvas(50, 40)
    # --- spawn da policia (alto a esquerda do centro)
    c.poly([(12, 1), (21, 1), (22, 4), (20, 7), (13, 7), (11, 4)])
    # rua da policia ate o A (desce) e corredor de cima ate o B (mercado de cima)
    c.rect(12, 7, 15, 12)
    c.rect(21, 2, 33, 4)
    c.lane([(32, 3), (35, 5)], 2.4)
    # sala da janela (policia vigia o meio por uma abertura)
    c.rect(22, 8, 26, 11)
    c.rect(21, 6, 22, 8)                       # passagem spawn -> janela
    c.rect(24, 12, 24, 13)                     # a janela (1 tile)
    # --- site A (esquerda, meia altura)
    c.poly([(2, 12), (7, 11), (16, 12), (16, 20), (13, 23), (4, 23), (2, 20)])
    c.fill(7, 15, 8, 16)                       # quiosque no meio do A
    # --- rampa do A (vindo do mercado de baixo) e rua do mercado
    c.lane([(9, 23), (11, 28), (15, 32)], 3.0)
    c.poly([(14, 31), (34, 31), (36, 35), (14, 36)])
    # --- palacete: patio com entrada pela rua do mercado e saida no A
    c.rect(17, 25, 21, 28)
    c.rect(19, 29, 20, 30)                     # porta do palacete (pela rua do mercado)
    c.lane([(18, 25), (16, 21)], 2.2)          # saida do palacete no A
    # --- spawn TR (embaixo a direita)
    c.poly([(34, 31), (45, 31), (47, 34), (46, 38), (33, 38), (32, 35)])
    # --- meio de cima (diagonal) e praca do meio
    c.lane([(34, 31), (31, 27), (28, 23)], 3.2)
    c.poly([(20, 14), (30, 14), (31, 19), (29, 23), (22, 23), (19, 19)])
    # conector meio -> A
    c.rect(16, 16, 19, 17)
    # --- apartamentos (B curto): corredor sinuoso de dentro dos predios
    c.lane([(30, 15), (32, 13), (32, 10), (35, 8)], 2.0)
    # --- B: rua do TR, patio do B, entrada principal
    c.lane([(42, 31), (42, 22)], 3.4)
    c.poly([(37, 14), (46, 14), (47, 21), (38, 21), (36, 18)])
    c.rect(40, 11, 43, 13)
    # --- site B (alto a direita)
    c.poly([(34, 2), (47, 2), (47, 10), (44, 12), (35, 11), (33, 7)])
    c.fill(42, 5, 43, 6)                       # fonte/banca no meio do B
    # --- zonas
    c.zone(13, 2, 20, 4, "D")
    c.zone(35, 34, 45, 37, "T")
    c.zone(3, 13, 15, 21, "A")
    c.zone(34, 3, 46, 10, "B")
    # --- coberturas
    c.put([(4, 14), (11, 14), (13, 18), (5, 20), (10, 21), (14, 13)])  # A
    c.put([(10, 26), (12, 29)])                                         # rampa
    c.put([(17, 33), (22, 32), (26, 34), (30, 32), (24, 35)])           # barracas do mercado
    c.put([(20, 27)])                                                   # palacete
    c.put([(23, 17), (27, 20), (21, 21), (29, 16)])                     # praca do meio
    c.put([(37, 4), (38, 4), (45, 4), (40, 8), (36, 9), (46, 8)])       # B
    c.put([(39, 16), (44, 18), (41, 20)])                               # patio do B
    c.put([(41, 26), (41, 27)], "v")                                    # carro na rua do B (vertical)
    c.put([(36, 33), (44, 37)])                                         # spawn TR
    c.put([(17, 3), (26, 3)])                                           # spawn CT / mercado de cima
    return c.finish()


# ====================================================================== DEPOSITO (porto de carga)
def deposito_layout():
    c = Canvas(46, 36)
    # --- portaria da policia (centro de cima)
    c.poly([(19, 1), (27, 1), (28, 4), (26, 6), (20, 6), (18, 4)])
    c.rect(19, 6, 27, 8)
    # --- galpao do A (fechado, com pilares e tres portas)
    c.rect(2, 2, 14, 12)
    for px, py in [(5, 5), (5, 9), (10, 5), (10, 9)]:
        c.fill(px, py, px, py)
    c.rect(4, 13, 5, 14)                       # porta sul (baia de carga)
    c.rect(15, 8, 16, 9)                       # porta leste (conector)
    c.rect(15, 3, 18, 4)                       # porta da policia
    # --- baia de carga e subida do TR ate o galpao
    c.poly([(2, 15), (10, 15), (11, 20), (8, 23), (2, 23)])
    c.lane([(5, 28), (5, 22)], 3.2)
    # --- spawn TR (embaixo a esquerda, entrada dos caminhoes)
    c.poly([(2, 27), (12, 26), (14, 30), (13, 34), (2, 34)])
    # --- meio: rampa diagonal dos guindastes e patio do meio
    c.lane([(11, 29), (17, 23), (21, 18)], 3.0)
    c.poly([(17, 12), (28, 12), (29, 17), (25, 21), (18, 19)])
    c.rect(22, 9, 24, 11)                      # vao entre os guindastes (meio -> policia)
    c.lane([(18, 14), (16, 9)], 2.2)           # conector meio -> porta leste do galpao
    c.lane([(28, 15), (32, 13)], 2.0)          # conector meio -> conteineres
    # --- cais: corredor comprido na beira da agua ate o lado direito
    c.rect(13, 32, 40, 34)
    c.lane([(40, 33), (42, 26), (41, 18)], 3.0)
    # --- patio de conteineres (B) e passagem da policia
    c.poly([(30, 2), (44, 2), (44, 16), (38, 19), (31, 16), (29, 8)])
    c.rect(28, 3, 30, 5)
    c.rect(32, 5, 33, 8, "k")
    c.rect(36, 3, 39, 3, "k")
    c.rect(40, 7, 41, 11, "k")
    c.rect(34, 12, 37, 13, "k")
    c.rect(42, 13, 43, 14, "k")
    # conteineres soltos pelo mapa (cobertura alta)
    c.rect(24, 15, 25, 16, "k")
    c.rect(19, 33, 21, 33, "k")
    c.rect(30, 32, 32, 32, "k")
    # --- zonas
    c.zone(20, 2, 26, 4, "D")
    c.zone(3, 29, 11, 33, "T")
    c.zone(3, 3, 13, 11, "A")
    c.zone(33, 3, 43, 13, "B")
    c.put([(3, 3), (8, 4), (12, 7), (7, 10), (3, 8)])                  # galpao
    c.put([(3, 18), (4, 18)], "v")                                    # caminhao na baia
    c.put([(8, 17), (8, 21)])
    c.put([(20, 14), (26, 17), (19, 17)])                             # meio
    c.put([(35, 6), (38, 9), (43, 4), (36, 10)])                      # B
    c.put([(26, 33), (36, 34), (15, 32)])                             # cais
    c.put([(42, 22), (40, 29)])
    c.put([(21, 7), (25, 7)])                                         # policia
    return c.finish()


# ====================================================================== METRO (estacao)
def metro_layout():
    c = Canvas(44, 32)
    # --- mezanino da policia
    c.poly([(17, 1), (27, 1), (28, 4), (26, 6), (18, 6), (16, 4)])
    c.rect(13, 3, 16, 4)                       # corredor CT -> A
    c.rect(28, 3, 30, 4)                       # corredor CT -> B
    c.rect(21, 7, 23, 10)                      # escada central (desce para os trilhos)
    # --- plataforma do A (em cima a esquerda) e bilheteria do B (em cima a direita)
    c.poly([(2, 2), (12, 2), (13, 6), (13, 10), (2, 10)])
    c.rect(3, 10, 4, 10)                       # escadas da plataforma A para os trilhos
    c.rect(10, 10, 11, 10)
    c.poly([(30, 2), (42, 2), (42, 9), (39, 11), (31, 10), (29, 6)])
    c.rect(34, 10, 35, 10)                     # escada da bilheteria para os trilhos
    c.lane([(40, 12), (41, 9)], 2.0)           # porta de servico (trilhos -> B)
    # --- salao dos trilhos: duas linhas com vagoes; os vaos ficam em lugares diferentes
    c.rect(2, 11, 41, 18)
    for x0, x1 in [(3, 10), (14, 22), (26, 33), (37, 40)]:
        c.rect(x0, 12, x1, 13, "r")
    for x0, x1 in [(6, 15), (19, 28), (32, 39)]:
        c.rect(x0, 16, x1, 17, "r")
    # --- spawn TR (rua, embaixo)
    c.poly([(17, 25), (27, 25), (28, 30), (16, 30)])
    # escada oeste (A longo), escada central (meio), tunel de servico (B)
    c.lane([(17, 27), (9, 25), (4, 21), (4, 19)], 2.6)
    c.rect(21, 19, 23, 24)
    c.lane([(27, 27), (35, 26), (40, 22), (40, 19)], 2.4)
    c.rect(8, 21, 12, 23)                      # bilheteria velha no caminho do A longo
    # --- zonas
    c.zone(18, 2, 26, 4, "D")
    c.zone(18, 27, 26, 29, "T")
    c.zone(3, 3, 12, 9, "A")
    c.zone(31, 3, 41, 9, "B")
    c.put([(5, 4), (9, 4), (5, 7), (9, 7), (11, 3)])                  # bancos/maquinas da plataforma
    c.put([(32, 6), (33, 6), (34, 6), (38, 6), (39, 6), (40, 4), (36, 9)])  # catracas e maquinas da bilheteria
    c.put([(12, 15), (29, 14), (2, 15), (41, 15)])                    # entre os trilhos
    c.put([(22, 21), (11, 22), (30, 26)])
    c.put([(19, 5), (25, 5)])
    c.fill(8, 14, 8, 14)                       # pilares entre os trilhos
    c.fill(20, 15, 20, 15)
    c.fill(27, 14, 27, 14)
    c.fill(36, 15, 36, 15)
    return c.finish()


# ====================================================================== dados de cada mapa
DESERT_LAMP = [1.0, 0.8, 0.58]
CT_LAMP = [0.7, 0.8, 1.0]


def vila():
    save({
        "id": "vila", "name": "Vila", "size": "GRANDE",
        "desc": "Vilarejo no deserto: A longo, passarela e tuneis",
        "layout": vila_layout(),
        "site_entrances": {"A": [[15, 4], [6, 12], [14, 10]], "B": [[33, 7.5], [38, 13], [40, 12]]},
        "staging": {
            "A": {"lane": {"at": [6, 26], "look": [5.5, 22], "entry": [[5.5, 22.5], [7, 17], [6, 12], [6, 8]]},
                  "mid": {"at": [23, 19], "look": [21, 15], "entry": [[21, 15], [17, 13], [14, 10], [10, 6]]},
                  "ct": {"at": [23.5, 14], "look": [23.5, 10], "entry": [[23.5, 10], [21, 6], [17, 4], [12, 6]]}},
            "B": {"lane": {"at": [40, 25], "look": [40, 21], "entry": [[40, 21], [37, 17], [38, 13], [39, 8]]},
                  "mid": {"at": [31, 21], "look": [34, 20], "entry": [[34, 20], [38, 22], [40, 20], [37, 16], [38, 12], [42, 9]]},
                  "ct": {"at": [23.5, 14], "look": [23.5, 10], "entry": [[23.5, 10], [26, 7.5], [31, 7.5], [37, 7]]}},
        },
        "control": [[[6, 27], [5.5, 22]], [[22, 19], [21, 15]], [[27, 24], [25, 17]], [[33, 21], [38, 22]], [[39, 30], [40, 24]]],
        "aggro": {"A": [[[5.5, 20], [5.5, 26]], [[16, 12], [20, 15]]], "B": [[[37, 17], [40, 23]], [[35, 20], [31, 21]]],
                  "MID": [[[24, 15], [26, 24]]]},
        "fallback": {"A": [[17, 4], [8, 6]], "B": [[30, 7.5], [37, 6]]},
        "off_angles": {"A": [[[3, 4], [6, 12]], [[11, 3], [14, 4]], [[12, 10], [6, 12]]],
                       "B": [[[45, 3], [38, 12]], [[34, 4], [33, 7.5]], [[43, 10], [38, 13]]]},
        "holds": {"A": [[[4, 6], [6, 12]], [[11, 9], [13, 11]], [[12, 5], [15, 4]], [[7, 10], [6, 13]]],
                  "B": [[[39, 4], [33, 7.5]], [[42, 10], [38, 13]], [[36, 6], [33, 7.5]], [[44, 6], [38, 13]]],
                  "MID": [[[23.5, 9], [24, 16]], [[21, 9], [23.5, 12]], [[26, 9], [23.5, 12]]]},
        "mid_ct": [23.5, 8],
        "lamps": [[[6, 4], DESERT_LAMP], [[11, 10], DESERT_LAMP], [[5, 15], DESERT_LAMP], [[5, 26], DESERT_LAMP],
                  [[18, 32], DESERT_LAMP], [[29, 34], DESERT_LAMP], [[26, 21], DESERT_LAMP], [[24, 15], DESERT_LAMP],
                  [[23, 3], CT_LAMP], [[24, 8], CT_LAMP], [[37, 8], DESERT_LAMP], [[43, 4], DESERT_LAMP],
                  [[40, 24], [1.0, 0.55, 0.3]], [[38, 16], [1.0, 0.55, 0.3]], [[38, 34], DESERT_LAMP], [[17, 12], DESERT_LAMP]],
        "theme": {
            "floor": "sand", "wall": "sandstone", "top": "adobe_top", "roof": "roof_flat", "roofs": True,
            "site": "stone_plaza", "spawn": "sand", "crates": "town",
            "floor_tint": [0.62, 0.6, 0.58], "zone_a": [0.68, 0.62, 0.56], "zone_b": [0.6, 0.61, 0.64],
            "wall_tint": [1.0, 0.96, 0.9], "trim": [0.92, 0.84, 0.7], "roof_tint": [0.86, 0.86, 0.88],
            "ambient": [0.52, 0.55, 0.66], "ambient_energy": 0.52, "moon": [1.0, 0.86, 0.7], "moon_energy": 0.5,
            "background": [0.05, 0.04, 0.035],
        },
    })


def medina():
    save({
        "id": "medina", "name": "Medina", "size": "GRANDE",
        "desc": "Cidade caiada: mercado, palacete e apartamentos",
        "layout": medina_layout(),
        "site_entrances": {"A": [[13.5, 12], [9, 22.5], [16, 16.5], [15.5, 21]],
                           "B": [[34, 4], [41.5, 12], [34.5, 9]]},
        "staging": {
            "A": {"lane": {"at": [14, 33], "look": [11, 28], "entry": [[11, 28], [9, 23], [8, 19]]},
                  "mid": {"at": [24, 19], "look": [19, 16.5], "entry": [[19, 16.5], [16, 16.5], [11, 17]]},
                  "ct": {"at": [19.5, 32], "look": [19.5, 29], "entry": [[19.5, 29], [19, 26], [16, 21], [12, 19]]}},
            "B": {"lane": {"at": [42, 23], "look": [42, 19], "entry": [[42, 18], [41.5, 12], [41, 8]]},
                  "mid": {"at": [29, 19], "look": [31, 14], "entry": [[31, 14], [32, 11], [35, 8], [38, 6]]},
                  "ct": {"at": [24, 15], "look": [24, 12.5], "entry": [[24, 12.5], [24, 9], [21.5, 7], [21, 3], [30, 3], [37, 5]]}},
        },
        "control": [[[12, 31], [10, 26]], [[19.5, 31], [19.5, 28]], [[30, 26], [25, 19]], [[29, 22], [31, 15]], [[42, 30], [42, 22]]],
        "aggro": {"A": [[[10, 24], [12, 30]], [[17, 23], [19, 27]]], "B": [[[42, 15], [42, 24]], [[33, 12], [30, 16]]],
                  "MID": [[[24, 11], [25, 19]]]},
        "fallback": {"A": [[13.5, 9], [10, 16]], "B": [[30, 3], [38, 5]]},
        "off_angles": {"A": [[[3, 13], [9, 22]], [[15, 13], [13.5, 11]], [[3, 21], [9, 22]]],
                       "B": [[[46, 3], [41.5, 12]], [[36, 3], [33, 7]], [[46, 9], [41.5, 12]]]},
        "holds": {"A": [[[6, 13], [9, 22]], [[12, 20], [9, 22]], [[11, 12], [13.5, 11]], [[14, 17], [17, 16.5]]],
                  "B": [[[39, 9], [41.5, 12]], [[44, 9], [41.5, 12]], [[36, 6], [34, 4]], [[38, 7], [34.5, 9]]],
                  "MID": [[[24, 10], [24, 16]], [[23, 9], [24, 13]], [[25, 9], [24, 13]]]},
        "mid_ct": [24, 9],
        "lamps": [[[14, 4], [1.0, 0.8, 0.55]], [[27, 3], DESERT_LAMP], [[24, 9], CT_LAMP], [[7, 13], DESERT_LAMP],
                  [[12, 19], DESERT_LAMP], [[10, 27], [1.0, 0.65, 0.35]], [[18, 33], [1.0, 0.6, 0.3]], [[27, 33], [1.0, 0.65, 0.35]],
                  [[19, 26], DESERT_LAMP], [[25, 17], DESERT_LAMP], [[31, 26], [1.0, 0.65, 0.35]], [[32, 12], [0.9, 0.8, 0.6]],
                  [[40, 4], [1.0, 0.8, 0.55]], [[45, 9], DESERT_LAMP], [[41, 17], DESERT_LAMP], [[42, 29], [1.0, 0.65, 0.35]],
                  [[39, 35], DESERT_LAMP]],
        "theme": {
            "floor": "cobble", "wall": "plaster", "top": "adobe_top", "roof": "roof_tiles", "roofs": True,
            "site": "stone_plaza", "spawn": "cobble", "crates": "market",
            "floor_tint": [0.78, 0.74, 0.68], "zone_a": [0.84, 0.76, 0.66], "zone_b": [0.74, 0.74, 0.76],
            "wall_tint": [1.0, 0.98, 0.95], "trim": [0.86, 0.8, 0.7],
            "ambient": [0.5, 0.52, 0.62], "ambient_energy": 0.5, "moon": [1.0, 0.76, 0.56], "moon_energy": 0.5,
            "background": [0.04, 0.04, 0.06],
        },
    })


SODIUM = [1.0, 0.74, 0.42]
FLUO = [0.85, 0.92, 1.0]


def deposito():
    save({
        "id": "deposito", "name": "Deposito", "size": "GRANDE",
        "desc": "Porto de carga: galpao no A, conteineres no B",
        "layout": deposito_layout(),
        "site_entrances": {"A": [[16, 3.5], [4.5, 13.5], [15.5, 8.5]], "B": [[29, 4], [41, 17], [31, 13]]},
        "staging": {
            "A": {"lane": {"at": [5, 25], "look": [5, 22], "entry": [[5, 21], [4.5, 13.5], [6, 8]]},
                  "mid": {"at": [20, 16], "look": [16, 10], "entry": [[17, 12], [15.5, 8.5], [11, 7]]},
                  "ct": {"at": [23, 12], "look": [23, 9], "entry": [[23, 9], [20, 7], [17, 3.5], [12, 4]]}},
            "B": {"lane": {"at": [41, 26], "look": [41, 20], "entry": [[41, 19], [41, 16], [38, 11]]},
                  "mid": {"at": [27, 15], "look": [31, 13], "entry": [[30, 14], [32, 13], [35, 10]]},
                  "ct": {"at": [23, 12], "look": [23, 9], "entry": [[23, 9], [26, 7], [29, 4], [35, 4]]}},
        },
        "control": [[[5, 26], [5, 22]], [[16, 25], [20, 19]], [[21, 18], [22, 13]], [[25, 33], [36, 33]], [[41, 28], [41, 20]]],
        "aggro": {"A": [[[4.5, 16], [5, 24]], [[17, 11], [19, 16]]], "B": [[[41, 19], [41, 27]], [[31, 14], [27, 16]]],
                  "MID": [[[23, 13], [18, 20]]]},
        "fallback": {"A": [[17, 3.5], [9, 6]], "B": [[28, 4], [36, 6]]},
        "off_angles": {"A": [[[3, 5], [4.5, 13]], [[13, 3], [16, 3.5]], [[13, 11], [15.5, 8.5]]],
                       "B": [[[43, 3], [41, 16]], [[33, 3], [29, 4]], [[43, 12], [38, 18]]]},
        "holds": {"A": [[[4, 11], [4.5, 14]], [[12, 9], [15.5, 8.5]], [[12, 4], [16, 3.5]], [[8, 8], [4.5, 13]]],
                  "B": [[[38, 15], [41, 18]], [[34, 10], [31, 13]], [[35, 4], [29, 4]], [[42, 6], [41, 16]]],
                  "MID": [[[23, 8], [23, 14]], [[21, 8], [23, 12]], [[25, 8], [23, 12]]]},
        "mid_ct": [23, 7],
        "lamps": [[[6, 7], SODIUM], [[11, 4], SODIUM], [[6, 19], SODIUM], [[7, 31], SODIUM], [[15, 26], SODIUM],
                  [[22, 15], SODIUM], [[27, 13], SODIUM], [[23, 3], CT_LAMP], [[35, 8], SODIUM], [[42, 5], SODIUM],
                  [[38, 16], SODIUM], [[18, 33], SODIUM], [[28, 33], SODIUM], [[37, 33], SODIUM], [[42, 24], SODIUM]],
        "theme": {
            "floor": "yard", "wall": "metal_wall", "top": "wall_top", "roof": "metal_wall", "roofs": True,
            "site": "site_plate", "spawn": "asphalt", "crates": "cargo",
            "floor_tint": [0.6, 0.6, 0.6], "zone_a": [0.64, 0.6, 0.54], "zone_b": [0.54, 0.6, 0.66],
            "wall_tint": [0.85, 0.83, 0.8], "trim": [0.8, 0.66, 0.3], "roof_tint": [0.62, 0.6, 0.58],
            "ambient": [0.5, 0.52, 0.58], "ambient_energy": 0.46, "moon": [0.85, 0.85, 1.0], "moon_energy": 0.32,
            "background": [0.02, 0.025, 0.035],
        },
    })


def metro():
    save({
        "id": "metro", "name": "Metro", "size": "MEDIO",
        "desc": "Estacao com vagoes nos trilhos do meio",
        "layout": metro_layout(),
        "site_entrances": {"A": [[14, 3.5], [3.5, 10], [10.5, 10]], "B": [[29, 3.5], [34.5, 10], [41, 10]]},
        "staging": {
            "A": {"lane": {"at": [4, 21], "look": [4, 18], "entry": [[4, 18], [3, 15], [2, 12.5], [3, 11], [3.5, 10], [5, 6]]},
                  "mid": {"at": [23, 22], "look": [22, 19], "entry": [[22, 18.5], [17, 16.5], [15, 14.5], [12, 12.5], [11, 11], [10.5, 10], [8, 6]]},
                  "ct": {"at": [24, 15], "look": [24, 11], "entry": [[24, 12.5], [22, 10], [22, 7], [17, 4], [14, 3.5], [9, 5]]}},
            "B": {"lane": {"at": [40, 21], "look": [40, 19], "entry": [[40, 18], [40.5, 16], [40, 14.5], [41, 12.5], [41, 10], [39, 7]]},
                  "mid": {"at": [23, 22], "look": [22, 19], "entry": [[22, 18.5], [30, 17], [31, 14.5], [35, 12.5], [34.5, 10], [36, 7]]},
                  "ct": {"at": [24, 15], "look": [24, 11], "entry": [[24, 12.5], [22, 10], [22, 7], [26, 4], [29, 3.5], [34, 4]]}},
        },
        "control": [[[4, 22], [4, 18]], [[9, 22], [4, 19]], [[22, 23], [22, 18]], [[33, 26], [39, 22]], [[40, 21], [40, 18]]],
        "aggro": {"A": [[[3, 11], [4, 19]], [[11, 11], [17, 16]]], "B": [[[41, 11], [40, 19]], [[35, 11], [30, 16]]],
                  "MID": [[[24, 14.5], [22, 19]]]},
        "fallback": {"A": [[15, 3.5], [8, 6]], "B": [[28, 3.5], [36, 6]]},
        "off_angles": {"A": [[[3, 3], [3.5, 10]], [[12, 9], [10.5, 10]], [[12, 4], [14, 3.5]]],
                       "B": [[[41, 3], [34.5, 10]], [[31, 8], [34.5, 10]], [[41, 8], [41, 10]]]},
        "holds": {"A": [[[4, 6], [3.5, 10]], [[10, 8], [10.5, 10]], [[11, 5], [14, 3.5]], [[7, 8], [3.5, 10]]],
                  "B": [[[37, 8], [34.5, 10]], [[40, 7], [41, 10]], [[32, 4], [29, 3.5]], [[35, 4], [34.5, 10]]],
                  "MID": [[[22, 8], [22, 12]], [[21, 9], [22, 11]], [[23, 9], [22, 11]]]},
        "mid_ct": [22, 7],
        "lamps": [[[5, 5], FLUO], [[10, 6], FLUO], [[35, 4], FLUO], [[38, 8], [0.5, 1.0, 0.75]], [[22, 3], FLUO],
                  [[8, 15], FLUO], [[20, 14], FLUO], [[32, 15], FLUO], [[2, 11], [1.0, 0.3, 0.25]], [[41, 18], [1.0, 0.3, 0.25]],
                  [[22, 11], FLUO], [[16, 18], FLUO], [[22, 27], [1.0, 0.8, 0.55]], [[7, 24], [1.0, 0.8, 0.5]],
                  [[37, 25], [1.0, 0.8, 0.5]], [[10, 22], [1.0, 0.85, 0.5]]],
        "theme": {
            "floor": "tile_floor", "wall": "tile_wall", "top": "wall_top", "roof": "asphalt", "roofs": True,
            "site": "site_plate", "spawn": "tile_floor", "crates": "metro",
            "floor_tint": [0.66, 0.68, 0.72], "zone_a": [0.72, 0.68, 0.62], "zone_b": [0.62, 0.68, 0.74],
            "wall_tint": [0.92, 0.94, 0.97], "trim": [0.2, 0.55, 0.58], "roof_tint": [0.42, 0.43, 0.48],
            "ambient": [0.5, 0.56, 0.66], "ambient_energy": 0.42, "moon": [0.8, 0.88, 1.0], "moon_energy": 0.28,
            "background": [0.015, 0.02, 0.03],
        },
    })


LAYOUTS = {"vila": vila_layout, "medina": medina_layout, "deposito": deposito_layout, "metro": metro_layout}


def preview_all(out):
    os.makedirs(out, exist_ok=True)
    for name, f in LAYOUTS.items():
        preview(f(), os.path.join(out, "draft_%s.png" % name))
        print("previa", name)


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "preview":
        preview_all(sys.argv[2])
    else:
        vila()
        medina()
        deposito()
        metro()
