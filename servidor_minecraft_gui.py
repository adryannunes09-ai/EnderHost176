import tkinter as tk
from tkinter import ttk, messagebox, scrolledtext
from ttkthemes import ThemedTk
import requests
import os
import subprocess
import psutil
import math
import pyperclip
from mcstatus import JavaServer
import time
import threading

# Diretório raiz
ROOT_DIR = os.path.join(os.path.expanduser("~"), "Desktop", "ServidoresMC")
if not os.path.exists(ROOT_DIR):
    os.makedirs(ROOT_DIR)

MOJANG_MANIFEST = "https://piston-meta.mojang.com/mc/game/version_manifest.json"
FORGE_PROMO = "https://files.minecraftforge.net/net/minecraftforge/forge/promotions_slim.json"
NEOFORGE_PROMO = "https://maven.neoforged.net/releases/net/neoforged/neoforge/promotions_slim.json"
FABRIC_LOADER = "https://meta.fabricmc.net/v2/versions/loader"
QUILT_LOADER = "https://meta.quiltmc.org/v3/versions/loader"

last_error = ""

def version_to_tuple(v):
    parts = v.split('.')
    return tuple(int(p) for p in parts if p.isdigit())

def get_versions():
    try:
        r = requests.get(MOJANG_MANIFEST, timeout=10)
        data = r.json()
        releases = [v['id'] for v in data['versions'] if v['type'] == 'release']
        min_ver = (1, 7, 10)
        filtered = [v for v in releases if version_to_tuple(v) >= min_ver]
        filtered.sort(key=version_to_tuple, reverse=True)
        return filtered
    except:
        return ['1.21.3', '1.21.1', '1.20.6', '1.20.1', '1.19.4', '1.18.2', '1.16.5', '1.12.2', '1.7.10']

def get_total_ram_gb():
    return round(psutil.virtual_memory().total / (1024 ** 3), 1)

def get_max_ram_allowed():
    total = get_total_ram_gb()
    return max(2, math.floor(total * 0.6))

def download_file(url, path, progress_callback=None):
    print(f"Baixando: {url}")
    r = requests.get(url, stream=True, timeout=60)
    r.raise_for_status()
    total_size = int(r.headers.get('content-length', 0))
    downloaded = 0
    with open(path, 'wb') as f:
        for chunk in r.iter_content(chunk_size=8192):
            if chunk:
                f.write(chunk)
                downloaded += len(chunk)
                if progress_callback and total_size > 0:
                    percent = (downloaded / total_size) * 100
                    progress_callback(percent)
    print(f"Download concluído: {path}")

def get_server_status(server_dir):
    properties_path = os.path.join(server_dir, "server.properties")
    if not os.path.exists(properties_path):
        return "Offline (Config não encontrada)"
    with open(properties_path, "r") as f:
        lines = f.readlines()
        port = 25565
        for line in lines:
            if line.startswith("server-port="):
                port = int(line.strip().split("=")[1])
                break
    try:
        server = JavaServer("localhost", port)
        status = server.status()
        return "Online" if status.players.online > 0 else "Online (vazio)"
    except:
        for proc in psutil.process_iter(['pid', 'name', 'cwd']):
            if proc.info['name'] == "java.exe" and proc.info['cwd'] == server_dir:
                return "Rodando / Reiniciando"
        return "Offline"

def list_servers():
    servers = []
    for d in os.listdir(ROOT_DIR):
        full_path = os.path.join(ROOT_DIR, d)
        if os.path.isdir(full_path) and os.path.exists(os.path.join(full_path, "server.properties")):
            status = get_server_status(full_path)
            servers.append((d, status, full_path))
    return servers

def refresh_list():
    for item in tree.get_children():
        tree.delete(item)
    servers = list_servers()
    for name, status, path in servers:
        tree.insert("", "end", values=(name, status), tags=(status.lower(),))
    tree.tag_configure("online", foreground="lime")
    tree.tag_configure("offline", foreground="red")
    tree.tag_configure("rodando / reiniciando", foreground="yellow")

def show_create_tab():
    notebook.select(1)

def show_main_tab():
    notebook.select(0)
    refresh_list()

def update_progress(percent):
    progress_bar['value'] = percent
    root.update_idletasks()

def do_create_thread():
    name = entry_name.get().strip()
    versao = combo_versao.get()
    tipo = combo_tipo.get()
    ram = int(slider_ram.get())
    motd = entry_motd.get().strip() or "Meu Servidor MC"
    
    status_label.config(text="Criando servidor... (pode demorar alguns minutos)", foreground="yellow")
    progress_bar['value'] = 0
    progress_bar.pack(pady=10)  # Usa pack() para mostrar - consistente com o resto da aba
    create_btn.config(state="disabled")
    
    server_dir = os.path.join(ROOT_DIR, name)
    jar_path = None
    start_file = "start.bat"
    
    try:
        os.makedirs(server_dir, exist_ok=True)
        os.makedirs(os.path.join(server_dir, "mods"), exist_ok=True)
        
        with open(os.path.join(server_dir, "eula.txt"), "w") as f:
            f.write("eula=true\n")
        with open(os.path.join(server_dir, "server.properties"), "w") as f:
            f.write(f"motd={motd}\nserver-port=25565\nonline-mode=true\ndifficulty=easy\nmax-players=20\n")
        
        if tipo == "Vanilla":
            update_progress(10)
            manifest = requests.get(MOJANG_MANIFEST).json()
            v_data = next((v for v in manifest['versions'] if v['id'] == versao), None)
            if not v_data: raise ValueError("Versão não encontrada")
            v_json = requests.get(v_data['url']).json()
            url = v_json['downloads']['server']['url']
            jar_path = os.path.join(server_dir, "server.jar")
            download_file(url, jar_path, update_progress)
            update_progress(100)
        
        elif tipo == "Forge":
            update_progress(10)
            promo = requests.get(FORGE_PROMO).json()
            promos = promo.get("promos", {})
            forge_ver = promos.get(f"{versao}-recommended") or promos.get(f"{versao}-latest")
            if not forge_ver:
                raise ValueError(f"Forge não disponível para {versao}")
            url = f"https://files.minecraftforge.net/maven/net/minecraftforge/forge/{versao}-{forge_ver}/forge-{versao}-{forge_ver}-installer.jar"
            installer = os.path.join(server_dir, "forge-installer.jar")
            download_file(url, installer, update_progress)
            update_progress(40)
            
            print("Executando Forge installer...")
            result = subprocess.run(["java", "-jar", installer, "--installServer"], cwd=server_dir, check=True, timeout=1200, capture_output=True, text=True)
            print("Installer stdout:", result.stdout[:500])
            print("Installer stderr:", result.stderr)
            update_progress(70)
            time.sleep(3)
            
            possible_jars = [f for f in os.listdir(server_dir) if f.startswith("forge-") and f.endswith(".jar") and "installer" not in f.lower()]
            if possible_jars:
                jar_path = os.path.join(server_dir, possible_jars[0])
            else:
                raise FileNotFoundError("Não encontrou o JAR do Forge após instalação")
            update_progress(100)
        
        elif tipo == "NeoForge":
            update_progress(10)
            promo = requests.get(NEOFORGE_PROMO).json()
            promos = promo.get("promos", {})
            nf_ver = promos.get(f"{versao}-recommended") or promos.get(f"{versao}-latest")
            if not nf_ver: raise ValueError(f"NeoForge não disponível")
            url = f"https://maven.neoforged.net/releases/net/neoforged/neoforge/{nf_ver}/neoforge-{nf_ver}-installer.jar"
            installer = os.path.join(server_dir, "neoforge-installer.jar")
            download_file(url, installer, update_progress)
            update_progress(40)
            subprocess.run(["java", "-jar", installer, "--installServer"], cwd=server_dir, check=True, timeout=900)
            possible_jars = [f for f in os.listdir(server_dir) if f.startswith("neoforge-") and f.endswith(".jar") and "installer" not in f.lower()]
            if possible_jars:
                jar_path = os.path.join(server_dir, possible_jars[0])
            else:
                raise FileNotFoundError("NeoForge JAR não encontrado")
            update_progress(100)
        
        elif tipo == "Fabric" or tipo == "Quilt":
            update_progress(10)
            loaders_url = FABRIC_LOADER if tipo == "Fabric" else QUILT_LOADER
            loaders = requests.get(loaders_url).json()
            loader_ver = loaders[0]['loader']['version']
            url = f"https://meta.fabricmc.net/v2/versions/loader/{versao}/{loader_ver}/server/jar" if tipo == "Fabric" else f"https://meta.quiltmc.org/v3/versions/loader/{versao}/{loader_ver}/server/jar"
            jar_name = "fabric-server.jar" if tipo == "Fabric" else "quilt-server.jar"
            jar_path = os.path.join(server_dir, jar_name)
            download_file(url, jar_path, update_progress)
            update_progress(100)

        if not jar_path or not os.path.exists(jar_path):
            raise FileNotFoundError("JAR principal não encontrado")

        with open(os.path.join(server_dir, start_file), "w", encoding="utf-8") as f:
            f.write(f'@echo off\ntitle {motd}\njava -Xms{ram//2}G -Xmx{ram}G -XX:+UseG1GC -jar "{os.path.basename(jar_path)}" nogui\npause\n')

        root.after(0, lambda: [
            messagebox.showinfo("Sucesso", f"Servidor '{name}' criado com sucesso!\nInicie pela lista ou com console."),
            show_main_tab(),
            refresh_list()
        ])

    except Exception as e:
        last_error = str(e)
        root.after(0, lambda: messagebox.showerror("Erro", f"Falha ao criar servidor:\n{str(e)}\nVeja o terminal para mais detalhes."))
    
    finally:
        root.after(0, lambda: [
            status_label.config(text="", foreground="black"),
            progress_bar.pack_forget(),  # Esconde a barra
            create_btn.config(state="normal")
        ])

def do_create():
    name = entry_name.get().strip()
    if not name:
        messagebox.showerror("Erro", "Digite um nome para o servidor!")
        return
    server_dir = os.path.join(ROOT_DIR, name)
    if os.path.exists(server_dir):
        messagebox.showerror("Erro", "Já existe um servidor com esse nome!")
        return
    threading.Thread(target=do_create_thread, daemon=True).start()

# Console embutido
def start_server_with_console(server_dir):
    jar_candidates = [f for f in os.listdir(server_dir) if f.endswith(".jar") and "installer" not in f.lower()]
    if not jar_candidates:
        messagebox.showerror("Erro", "Nenhum arquivo .jar encontrado na pasta do servidor!")
        return
    
    jar_file = jar_candidates[0]
    ram = int(slider_ram.get())  # usa valor do slider

    console_win = tk.Toplevel(root)
    console_win.title(f"Console - {os.path.basename(server_dir)}")
    console_win.geometry("900x600")
    console_win.configure(bg="#1e1e1e")

    text_console = scrolledtext.ScrolledText(console_win, bg="#0d1117", fg="#c9d1d9", font=("Consolas", 10), insertbackground="white")
    text_console.pack(fill="both", expand=True, padx=5, pady=5)

    def append_text(line):
        text_console.insert(tk.END, line)
        text_console.see(tk.END)

    def read_output():
        try:
            line = proc.stdout.readline()
            if line:
                append_text(line)
            if proc.poll() is None:
                root.after(100, read_output)
            else:
                append_text("\n\n>>> Servidor encerrado <<<\n")
        except:
            pass

    try:
        cmd = [
            "java",
            f"-Xms{ram//2}G",
            f"-Xmx{ram}G",
            "-XX:+UseG1GC",
            "-jar", jar_file,
            "nogui"
        ]
        proc = subprocess.Popen(
            cmd,
            cwd=server_dir,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            bufsize=1,
            universal_newlines=True
        )
        append_text("Iniciando servidor...\n")
        root.after(100, read_output)
    except Exception as e:
        append_text(f"Erro ao iniciar servidor: {e}\n")

# Janela de edição
def edit_server(event):
    selected = tree.selection()
    if not selected:
        return
    item = tree.item(selected[0])
    name = item['values'][0]
    path = os.path.join(ROOT_DIR, name)
    
    edit_win = tk.Toplevel(root)
    edit_win.title(f"Editar {name}")
    edit_win.geometry("600x500")
    edit_win.configure(bg="#2d2d2d")
    
    ttk.Label(edit_win, text=f"Servidor: {name}", font=("Segoe UI", 12, "bold")).pack(pady=10)
    
    text_edit = scrolledtext.ScrolledText(edit_win, height=12, bg="#3d3d3d", fg="white", font=("Consolas", 10))
    text_edit.pack(fill="both", expand=True, padx=10, pady=5)
    
    properties_path = os.path.join(path, "server.properties")
    try:
        with open(properties_path, "r", encoding="utf-8") as f:
            text_edit.insert(tk.END, f.read())
    except:
        text_edit.insert(tk.END, "# Arquivo server.properties não encontrado")
    
    def save_configs():
        try:
            with open(properties_path, "w", encoding="utf-8") as f:
                f.write(text_edit.get(1.0, tk.END))
            messagebox.showinfo("Salvo", "Configurações salvas com sucesso!")
        except Exception as e:
            messagebox.showerror("Erro", f"Não conseguiu salvar: {e}")
    
    ttk.Button(edit_win, text="Salvar Configs", command=save_configs).pack(pady=10)
    
    def start_external():
        start_file = "run.bat" if os.path.exists(os.path.join(path, "run.bat")) else "start.bat"
        bat_path = os.path.join(path, start_file)
        if os.path.exists(bat_path):
            subprocess.Popen(bat_path, cwd=path, shell=True)
            messagebox.showinfo("Iniciado", "Servidor iniciado em janela separada")
        else:
            messagebox.showerror("Erro", "Arquivo de inicialização não encontrado!")
    
    ttk.Button(edit_win, text="Iniciar (janela separada)", command=start_external).pack(pady=5)
    
    ttk.Button(edit_win, text="Iniciar com Console aqui", command=lambda: start_server_with_console(path)).pack(pady=5)

# Interface principal
root = ThemedTk(theme="equilux")
root.title("Gerenciador de Servidores Minecraft")
root.geometry("700x600")
root.configure(bg="#2d2d2d")

notebook = ttk.Notebook(root)
notebook.pack(fill="both", expand=True, padx=10, pady=10)

# Aba Servidores
main_tab = ttk.Frame(notebook)
notebook.add(main_tab, text="Servidores")

ttk.Label(main_tab, text="Servidores Criados", font=("Segoe UI", 16, "bold")).pack(pady=15)

tree = ttk.Treeview(main_tab, columns=("Nome", "Estado"), show="headings", height=12)
tree.heading("Nome", text="Nome")
tree.heading("Estado", text="Estado")
tree.column("Nome", width=250)
tree.column("Estado", width=200)
tree.pack(fill="both", expand=True)

ttk.Button(main_tab, text="Atualizar Lista", command=refresh_list).pack(pady=10)
ttk.Button(main_tab, text="Criar Novo Servidor", command=show_create_tab).pack(pady=5)
ttk.Button(main_tab, text="Copiar Último Erro", command=lambda: pyperclip.copy(last_error) if last_error else None).pack(pady=5)

tree.bind("<Double-1>", edit_server)

# Aba Criar
create_tab = ttk.Frame(notebook)
notebook.add(create_tab, text="Criar Servidor")

ttk.Label(create_tab, text="Nome do Servidor:", font=("Segoe UI", 10)).pack(pady=8)
entry_name = ttk.Entry(create_tab, width=45)
entry_name.pack()

ttk.Label(create_tab, text="Tipo de Loader:", font=("Segoe UI", 10)).pack(pady=8)
combo_tipo = ttk.Combobox(create_tab, values=["Vanilla", "Forge", "NeoForge", "Fabric", "Quilt"], state="readonly", width=40)
combo_tipo.current(0)
combo_tipo.pack()

ttk.Label(create_tab, text="Versão do Minecraft:", font=("Segoe UI", 10)).pack(pady=8)
combo_versao = ttk.Combobox(create_tab, values=get_versions(), state="readonly", width=40)
combo_versao.pack()

ttk.Label(create_tab, text=f"RAM (máx recomendado: {get_max_ram_allowed()} GB)", font=("Segoe UI", 10)).pack(pady=8)
slider_ram = ttk.Scale(create_tab, from_=2, to=get_max_ram_allowed(), orient="horizontal", length=400)
slider_ram.set(get_max_ram_allowed() // 2)
slider_ram.pack()

ram_label = ttk.Label(create_tab, text=f"RAM alocada: {int(slider_ram.get())} GB")
ram_label.pack(pady=5)

def update_ram_label(e):
    ram_label.config(text=f"RAM alocada: {int(slider_ram.get())} GB")
slider_ram.bind("<Motion>", update_ram_label)

ttk.Label(create_tab, text="MOTD (mensagem do servidor):", font=("Segoe UI", 10)).pack(pady=8)
entry_motd = ttk.Entry(create_tab, width=45)
entry_motd.insert(0, "Meu Servidor Minecraft")
entry_motd.pack()

status_label = ttk.Label(create_tab, text="", font=("Segoe UI", 10), foreground="yellow")
status_label.pack(pady=10)

progress_bar = ttk.Progressbar(create_tab, orient="horizontal", length=400, mode="determinate")
progress_bar.pack_forget()  # Escondido inicialmente

create_btn = ttk.Button(create_tab, text="Criar Servidor", command=do_create)
create_btn.pack(pady=20)

ttk.Button(create_tab, text="Voltar", command=show_main_tab).pack(pady=5)

refresh_list()
root.mainloop()