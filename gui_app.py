import customtkinter as ctk
import threading
import logging
from core_logic import GDriveOptimizerCore

class GUILogger(logging.Handler):
    def __init__(self, text_widget):
        super().__init__()
        self.text_widget = text_widget

    def emit(self, record):
        msg = self.format(record)
        def append():
            self.text_widget.configure(state="normal")
            self.text_widget.insert("end", msg + "\n")
            self.text_widget.configure(state="disabled")
            self.text_widget.yview("end")
        self.text_widget.after(0, append)

class GDriveOptimizerApp(ctk.CTk):
    def __init__(self):
        super().__init__()

        self.title("GDrive Manager - Ultimate Optimizer")
        self.geometry("600x450")
        ctk.set_appearance_mode("System")
        ctk.set_default_color_theme("blue")

        self.grid_columnconfigure(0, weight=1)
        self.grid_rowconfigure(2, weight=1)

        self.title_label = ctk.CTkLabel(self, text="Google Drive Optimizer \U0001F680", font=ctk.CTkFont(size=24, weight="bold"))
        self.title_label.grid(row=0, column=0, padx=20, pady=(20, 10))

        self.start_btn = ctk.CTkButton(self, text="Start Optimization", font=ctk.CTkFont(size=16), command=self.start_optimization)
        self.start_btn.grid(row=1, column=0, padx=20, pady=10)

        self.log_box = ctk.CTkTextbox(self, state="disabled", font=ctk.CTkFont(family="Consolas", size=12))
        self.log_box.grid(row=2, column=0, padx=20, pady=(10, 20), sticky="nsew")

        self.progress = ctk.CTkProgressBar(self, mode="indeterminate")
        self.progress.grid(row=3, column=0, padx=20, pady=(0, 20), sticky="ew")
        self.progress.set(0)

        # Setup Logging
        logger = logging.getLogger("GUI_LOGGER")
        logger.setLevel(logging.INFO)
        gui_handler = GUILogger(self.log_box)
        formatter = logging.Formatter('[%(levelname)s] %(message)s')
        gui_handler.setFormatter(formatter)
        logger.addHandler(gui_handler)

        self.core = GDriveOptimizerCore(logger=logger)

    def start_optimization(self):
        self.start_btn.configure(state="disabled")
        self.progress.start()

        # Run optimization in a background thread to prevent GUI freezing
        threading.Thread(target=self.run_task, daemon=True).start()

    def run_task(self):
        try:
            self.core.run_full_sequence()
        except Exception as e:
            self.core.log(f"An unexpected error occurred: {e}", "error")
        finally:
            self.after(0, self.finish_task)

    def finish_task(self):
        self.progress.stop()
        self.progress.set(1)
        self.start_btn.configure(state="normal", text="Run Again")

if __name__ == "__main__":
    app = GDriveOptimizerApp()
    app.mainloop()
