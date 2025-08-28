// Отладочная функция
function DebugPrint(message) {
    $.Msg("[STARSERIES_PANEL] " + message);
}

// Глобальные переменные
var g_ContractPanel = {
    currentContract: null,
    isVisible: true
};

// Инициализация при загрузке
$.Msg("=== CONTRACT PANEL JS LOADING ===");
$.Msg("=== PANORAMA UI SCRIPT STARTED ===");
DebugPrint("Loading contract_panel.js");
DebugPrint("Script execution started successfully");

// Функция переключения видимости панели
function ToggleContractPanel() {
    DebugPrint("Toggle button clicked");
    
    var mainPanel = $("#ContractMainPanel");
    var toggleText = $("#ContractToggleText");
    
    if (mainPanel && toggleText) {
        if (g_ContractPanel.isVisible) {
            mainPanel.AddClass("Hidden");
            toggleText.text = "▼";
            g_ContractPanel.isVisible = false;
            DebugPrint("Panel hidden");
        } else {
            mainPanel.RemoveClass("Hidden");
            toggleText.text = "▲";
            g_ContractPanel.isVisible = true;
            DebugPrint("Panel shown");
        }
    } else {
        DebugPrint("ERROR: Toggle elements not found");
    }
}

// Обработчики событий от сервера
function OnContractAssigned(data) {
    DebugPrint("=== CONTRACT ASSIGNED EVENT RECEIVED ===");
    DebugPrint("Event data received:");
    DebugPrint("- Player ID: " + (data.playerID || "UNDEFINED"));
    DebugPrint("- Contract ID: " + (data.id || "UNDEFINED"));
    DebugPrint("- Contract text: " + (data.text || "UNDEFINED"));
    DebugPrint("- Description: " + (data.description || "UNDEFINED"));
    DebugPrint("- Progress: " + (data.progress || "0") + "/" + (data.required || "0"));
    DebugPrint("- Type: " + (data.type || "UNDEFINED"));
    DebugPrint("- Assigned to: " + (data.assignedTo || "UNDEFINED"));
    DebugPrint("- Assigned hero: " + (data.assignedHero || "UNDEFINED"));
    DebugPrint("- Is owner: " + (data.isOwner || "false"));
    
    // Находим элементы
    var titleLabel = $("#ContractTitle");
    var descLabel = $("#ContractDescription");
    var progressLabel = $("#ContractProgressText");
    var noContractPanel = $("#NoContractPanel");
    var activeContractPanel = $("#ActiveContractPanel");
    
    DebugPrint("Element search results:");
    DebugPrint("- ContractTitle: " + (titleLabel ? "FOUND" : "NOT FOUND"));
    DebugPrint("- ContractDescription: " + (descLabel ? "FOUND" : "NOT FOUND"));
    DebugPrint("- ContractProgressText: " + (progressLabel ? "FOUND" : "NOT FOUND"));
    DebugPrint("- NoContractPanel: " + (noContractPanel ? "FOUND" : "NOT FOUND"));
    DebugPrint("- ActiveContractPanel: " + (activeContractPanel ? "FOUND" : "NOT FOUND"));
    
    // Формируем текст в зависимости от типа контракта
    var displayTitle = data.text;
    var displayDescription = data.description;
    var displayProgress = data.progress + "/" + data.required;
    
    // Для персональных контрактов добавляем информацию о назначении
    if (data.type === "personal") {
        var safeAssignedTo = data.assignedTo;
        if (!safeAssignedTo || safeAssignedTo === "") {
            var sid = data.steamAccountID || null;
            if (sid) safeAssignedTo = "Player_" + sid;
            else safeAssignedTo = "Player_" + (data.playerID !== undefined ? data.playerID : "?");
        }
        if (data.isOwner) {
            displayTitle = "🎯 " + data.text;
            displayDescription = "Ваш персональный контракт";
        } else {
            displayTitle = "👤 " + data.text;
            displayDescription = "Контракт для " + safeAssignedTo + " (" + data.assignedHero + ")";
        }
    }
    // Для командных контрактов
    else if (data.type === "team") {
        displayTitle = "⚔️ " + data.text;
        displayDescription = "Командный контракт для всех игроков";
    }
    
    // Обновляем текст
    if (titleLabel) {
        titleLabel.text = displayTitle;
        DebugPrint("Updated title: " + displayTitle);
    }
    if (descLabel) {
        descLabel.text = displayDescription;
        DebugPrint("Updated description: " + displayDescription);
    }
    if (progressLabel) {
        progressLabel.text = displayProgress;
        DebugPrint("Updated progress: " + displayProgress);
    }
    
    // Переключаем панели
    if (noContractPanel) {
        noContractPanel.AddClass("Hidden");
        DebugPrint("Hidden NoContractPanel");
    }
    if (activeContractPanel) {
        activeContractPanel.RemoveClass("Hidden");
        DebugPrint("Shown ActiveContractPanel");
    }
    
    g_ContractPanel.currentContract = data;
    DebugPrint("=== CONTRACT ASSIGNED EVENT PROCESSED ===");
}

function OnContractProgressUpdate(data) {
    DebugPrint("=== CONTRACT PROGRESS UPDATE ===");
    DebugPrint("Progress: " + data.progress + "/" + data.required);
    
    var progressLabel = $("#ContractProgressText");
    if (progressLabel) {
        progressLabel.text = data.progress + "/" + data.required;
        DebugPrint("Progress updated");
    }
}

function OnContractCompleted(data) {
    DebugPrint("=== CONTRACT COMPLETED ===");
    DebugPrint("Contract completed: " + data.id);
    DebugPrint("Completed by: " + (data.completedBy || "Unknown"));
    DebugPrint("Is owner: " + (data.isOwner || "false"));
    
    var noContractPanel = $("#NoContractPanel");
    var activeContractPanel = $("#ActiveContractPanel");
    var completedPanel = $("#CompletedContractPanel");
    var completedText = $("#CompletedContractText");
    
    // Обновляем текст завершения в зависимости от типа
    var completionMessage = "КОНТРАКТ ВЫПОЛНЕН!";
    if (data.completedBy) {
        if (data.isOwner) {
            completionMessage = "ВЫ ВЫПОЛНИЛИ КОНТРАКТ!";
        } else {
            completionMessage = "КОНТРАКТ ВЫПОЛНЕН!\n" + data.completedBy;
        }
    }
    
    if (completedText) {
        completedText.text = completionMessage;
    }
    
    if (activeContractPanel) activeContractPanel.AddClass("Hidden");
    if (completedPanel) {
        completedPanel.RemoveClass("Hidden");
        // Через 3 секунды скрываем и показываем "нет контракта"
        $.Schedule(3.0, function() {
            if (completedPanel) completedPanel.AddClass("Hidden");
            if (noContractPanel) noContractPanel.RemoveClass("Hidden");
        });
    }
    
    g_ContractPanel.currentContract = null;
}

function OnContractCancelled(data) {
    DebugPrint("=== CONTRACT CANCELLED ===");
    DebugPrint("Contract cancelled: " + (data.id || "unknown"));
    
    var noContractPanel = $("#NoContractPanel");
    var activeContractPanel = $("#ActiveContractPanel");
    
    if (activeContractPanel) activeContractPanel.AddClass("Hidden");
    if (noContractPanel) noContractPanel.RemoveClass("Hidden");
    
    g_ContractPanel.currentContract = null;
}

// Регистрируем обработчики событий
DebugPrint("=== REGISTERING GAME EVENTS ===");

DebugPrint("Subscribing to contract_assigned event...");
GameEvents.Subscribe("contract_assigned", OnContractAssigned);

DebugPrint("Subscribing to contract_progress_update event...");
GameEvents.Subscribe("contract_progress_update", OnContractProgressUpdate);

DebugPrint("Subscribing to contract_completed event...");
GameEvents.Subscribe("contract_completed", OnContractCompleted);

DebugPrint("Subscribing to contract_cancelled event...");
GameEvents.Subscribe("contract_cancelled", OnContractCancelled);

DebugPrint("Subscribing to contract_system_initialized event...");
GameEvents.Subscribe("contract_system_initialized", function(data) {
    DebugPrint("=== CONTRACT SYSTEM INITIALIZED EVENT RECEIVED ===");
    DebugPrint("Player ID: " + (data.playerID || "UNDEFINED"));
    DebugPrint("Contract system is ready for player " + data.playerID);
});

DebugPrint("=== ALL GAME EVENTS REGISTERED ===");

// Инициализация панели
function InitializePanel() {
    DebugPrint("=== INITIALIZING PANEL ===");
    
    // Находим кнопку переключения и добавляем обработчик
    var toggleButton = $("#ContractToggleButton");
    if (toggleButton) {
        DebugPrint("Toggle button found, setting up click handler");
        toggleButton.SetPanelEvent("onactivate", ToggleContractPanel);
    } else {
        DebugPrint("ERROR: Toggle button not found");
    }
    
    DebugPrint("=== PANEL INITIALIZATION COMPLETED ===");
}

// Запускаем инициализацию
DebugPrint("Scheduling panel initialization...");
$.Schedule(0.1, InitializePanel);

DebugPrint("*** CONTRACT PANEL SCRIPT EXECUTION COMPLETED ***");