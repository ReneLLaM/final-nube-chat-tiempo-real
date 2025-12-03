// Configuración
const API_URL = '';

// Variables globales
let socket = null;
let currentUser = null;
let currentRoom = 1;
let isConnected = false;
let rooms = [];
let notifications = new Map();
let backendInfo = { 
  container_id: 'N/A', 
  hostname: 'N/A',
  pid: 'N/A', 
  uptime: 0,
  connections: 0,
  memory: { used: 0, total: 0 },
  client_ip: 'N/A'
};
let frontendHost = 'N/A';
let socketContainerId = null;

// Elementos del DOM
const usernameInput = document.getElementById('usernameInput');
const passwordInput = document.getElementById('passwordInput');
const loginBtn = document.getElementById('loginBtn');
const registerBtn = document.getElementById('registerBtn');
const disconnectBtn = document.getElementById('disconnectBtn');
const messageInput = document.getElementById('messageInput');
const sendBtn = document.getElementById('sendBtn');
const messagesContainer = document.getElementById('messagesContainer');
const roomsList = document.getElementById('roomsList');
const usersList = document.getElementById('usersList');
const statusSpan = document.getElementById('status');
const roomTitle = document.getElementById('roomTitle');
const roomDesc = document.getElementById('roomDesc');
const userCount = document.getElementById('userCount');
const typingIndicator = document.getElementById('typingIndicator');
const typingUser = document.getElementById('typingUser');
const notification = document.getElementById('notification');
const createRoomBtn = document.getElementById('createRoomBtn');

// ==================== INICIALIZACIÓN ====================

document.addEventListener('DOMContentLoaded', () => {
    getFrontendInfo();
    getBackendInfo();
    loadRooms();
    setupEventListeners();
    
    // Verificar token guardado
    const savedToken = localStorage.getItem('chat_token');
    if (savedToken) {
        const savedUser = localStorage.getItem('chat_username');
        if (savedUser) {
            currentUser = savedUser;
            usernameInput.value = savedUser;
            connectSocket(savedToken);
            updateUIConnected();
        }
    }
});

// ==================== INFORMACIÓN DE SERVIDORES ====================

function getFrontendDisplayName(hostHeader) {
    if (!hostHeader) {
        return 'N/A';
    }

    const cleanHost = hostHeader.trim();
    return `Frontend (${cleanHost})`;
}

async function getFrontendInfo() {
    try {
        const response = await fetch(`${API_URL}/`);
        if (!response.ok) {
            throw new Error('Frontend health check failed');
        }

        const hostHeader = response.headers.get('X-Frontend-Host');
        if (hostHeader) {
            frontendHost = getFrontendDisplayName(hostHeader);
        } else {
            frontendHost = 'Desconocido';
        }

        updateBackendDisplay();
    } catch (err) {
        console.error('Error obteniendo info del frontend:', err);
        frontendHost = 'N/A';
        updateBackendDisplay();
    }
}

async function getBackendInfo() {
    try {
        const response = await fetch(`${API_URL}/api/health`);
        if (!response.ok) throw new Error('Health check failed');
        
        const data = await response.json();
        
        backendInfo = {
            container_id: data.container_id || data.hostname?.substring(0, 12) || 'N/A',
            hostname: data.hostname || 'N/A',
            pid: data.pid || 'N/A',
            uptime: Math.floor(data.uptime || 0),
            connections: data.connections || 0,
            memory: data.memory || { used: 0, total: 0 },
            client_ip: data.client_ip || 'N/A'
        };
        
        updateBackendDisplay();
    } catch (err) {
        console.error('Error obteniendo info del backend:', err);
        backendInfo = {
            ...backendInfo,
            container_id: 'ERROR'
        };
        updateBackendDisplay();
    }
}

function updateBackendDisplay() {
    let existingDiv = document.getElementById('backendInfo');
    if (existingDiv) {
        existingDiv.remove();
    }

    const infoDiv = document.createElement('div');
    infoDiv.id = 'backendInfo';
    const memUsed = backendInfo.memory?.used || 0;
    const memTotal = backendInfo.memory?.total || 0;
    const memPercent = backendInfo.memory?.percent != null
        ? backendInfo.memory.percent
        : (memTotal ? Math.round((memUsed / memTotal) * 100) : 0);

    const displayContainerId = socketContainerId || backendInfo.container_id;

    const hostnameLabel = backendInfo.hostname && backendInfo.hostname !== displayContainerId
        ? `<div class="info-subvalue">${backendInfo.hostname}</div>`
        : '';

    infoDiv.innerHTML = `
        <div class="info-title">⚡ SISTEMA DE BALANCEO DE CARGA ACTIVO ⚡</div>
        <div class="info-grid">
            <div class="info-item">
                <div class="info-label">🖥️ Backend Container</div>
                <div class="info-value">
                    ${displayContainerId}
                    ${hostnameLabel}
                </div>
            </div>
            <div class="info-item">
                <div class="info-label">🔄 PID / Conexiones</div>
                <div class="info-value">${backendInfo.pid} / ${backendInfo.connections}</div>
            </div>
            <div class="info-item">
                <div class="info-label">⏱️ Tiempo Activo</div>
                <div class="info-value">${Math.floor(backendInfo.uptime / 60)}m ${backendInfo.uptime % 60}s</div>
            </div>
            <div class="info-item">
                <div class="info-label">🌐 Frontend Upstream</div>
                <div class="info-value">${frontendHost}</div>
            </div>
            <div class="info-item">
                <div class="info-label">📍 IP Cliente (para ip_hash)</div>
                <div class="info-value">${backendInfo.client_ip || 'N/A'}</div>
            </div>
            <div class="info-item">
                <div class="info-label">💾 Memoria Backend</div>
                <div class="info-value">${memUsed}MB / ${memTotal}MB (${memPercent}%)</div>
            </div>
            <div class="info-item">
                <div class="info-label">📊 Estado</div>
                <div class="info-value status-ok">✓ CONECTADO</div>
            </div>
        </div>
    `;
    
    document.body.insertBefore(infoDiv, document.body.firstChild);
}

// ==================== EVENT LISTENERS ====================

function setupEventListeners() {
    loginBtn.addEventListener('click', () => authenticateUser('login'));
    registerBtn.addEventListener('click', () => authenticateUser('register'));
    disconnectBtn.addEventListener('click', disconnectUser);
    sendBtn.addEventListener('click', sendMessage);
    createRoomBtn.addEventListener('click', createNewRoom);
    
    messageInput.addEventListener('keypress', (e) => {
    if (e.key === 'Enter' && !e.shiftKey) {
            e.preventDefault();
            sendMessage();
        }
    });
    
    messageInput.addEventListener('input', () => {
        if (socket && isConnected) {
            socket.emit('typing', { roomId: currentRoom });
        }
    });
    
    usernameInput.addEventListener('keypress', (e) => {
        if (e.key === 'Enter') {
            e.preventDefault();
            if (loginBtn.disabled === false) {
                authenticateUser('login');
            }
        }
    });
    
    passwordInput.addEventListener('keypress', (e) => {
        if (e.key === 'Enter') {
            e.preventDefault();
            if (loginBtn.disabled === false) {
                authenticateUser('login');
            }
        }
    });
}

// ==================== SALAS ====================

async function createNewRoom() {
    const roomName = prompt('Nombre de la sala:');
    if (!roomName || roomName.trim() === '') {
        showNotification('Nombre de sala inválido', 'error');
        return;
    }

    const description = prompt('Descripción (opcional):');

    try {
        const response = await fetch(`${API_URL}/api/rooms`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({
                room_name: roomName.trim(),
                description: description || 'Sala de chat'
            })
        });

        if (!response.ok) {
            throw new Error('Error al crear sala');
        }

        const newRoom = await response.json();

        if (!rooms.some(room => room.id === newRoom.id)) {
            rooms.push(newRoom);
        }
        renderRooms();
        selectRoom(newRoom);
        showNotification(`Sala "${roomName}" creada exitosamente`, 'success');
    } catch (err) {
        console.error('Error al crear sala:', err);
        showNotification('Error al crear sala', 'error');
    }
}

async function loadRooms() {
    try {
        const response = await fetch(`${API_URL}/api/rooms`);
        if (!response.ok) throw new Error('Error loading rooms');
        
        rooms = await response.json();
        renderRooms();
        
        if (rooms.length > 0 && !currentRoom) {
            selectRoom(rooms[0]);
        }
    } catch (err) {
        console.error('Error cargando salas:', err);
        showNotification('Error al cargar salas', 'error');
        roomsList.innerHTML = '<div class="room-item loading">Error al cargar salas</div>';
    }
}

function renderRooms() {
    roomsList.innerHTML = '';
    
    if (rooms.length === 0) {
        roomsList.innerHTML = '<div class="room-item loading">No hay salas disponibles</div>';
        return;
    }
    
    rooms.forEach(room => {
        const roomItem = document.createElement('div');
        roomItem.className = `room-item ${room.id === currentRoom ? 'active' : ''}`;

        const nameSpan = document.createElement('span');
        nameSpan.textContent = room.room_name;
        roomItem.appendChild(nameSpan);

        const count = notifications.get(room.id) || 0;
        if (count > 0 && room.id !== currentRoom) {
            const badge = document.createElement('span');
            badge.className = 'notification-badge';
            badge.textContent = count > 99 ? '99+' : count;
            roomItem.appendChild(badge);
        }

        roomItem.addEventListener('click', () => selectRoom(room));
        roomsList.appendChild(roomItem);
    });
}

function selectRoom(room) {
    if (!room) return;
    
    currentRoom = room.id;
    roomTitle.textContent = room.room_name;
    roomDesc.textContent = room.description || 'Sala de chat';
    messagesContainer.innerHTML = '';
    
    notifications.delete(room.id);
    renderRooms();
    loadMessages();

    if (isConnected && socket) {
        socket.emit('user_join', {
            username: currentUser,
            roomId: currentRoom
        });
    }
}

async function loadMessages() {
    try {
        const response = await fetch(`${API_URL}/api/messages/${currentRoom}`);
        if (!response.ok) throw new Error('Error loading messages');
        
        const messages = await response.json();
        messagesContainer.innerHTML = '';
        
        if (messages.length === 0) {
            messagesContainer.innerHTML = `
                <div class="welcome-message">
                    <div class="welcome-icon">💬</div>
                    <h3>Sin mensajes aún</h3>
                    <p>Sé el primero en escribir algo</p>
                </div>
            `;
        } else {
            messages.forEach(msg => {
                const isOwn = currentUser && msg.username === currentUser;
                displayMessage(msg.username, msg.message_text, msg.created_at, !!isOwn, msg.container_id || null);
            });
        }
        
        scrollToBottom();
    } catch (err) {
        console.error('Error cargando mensajes:', err);
    }
}

// ==================== AUTENTICACIÓN ====================

async function authenticateUser(type) {
    const username = usernameInput.value.trim();
    const password = passwordInput.value.trim();

    if (!username || !password) {
        showNotification('Usuario y contraseña requeridos', 'error');
        return;
    }

    if (password.length < 6) {
        showNotification('La contraseña debe tener al menos 6 caracteres', 'error');
        return;
    }

    try {
        const endpoint = type === 'login' ? '/api/login' : '/api/users';
        const body = type === 'login'
            ? { username, password }
            : { username, email: `${username}@chat.local`, password };

        const response = await fetch(`${API_URL}${endpoint}`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify(body)
        });

        const data = await response.json();

        if (!response.ok) {
            throw new Error(data.error || 'Error de autenticación');
        }

        localStorage.setItem('chat_token', data.token);
        localStorage.setItem('chat_username', data.user.username);
        currentUser = data.user.username;

        connectSocket(data.token);
        updateUIConnected();

        showNotification(`¡Bienvenido ${currentUser}!`, 'success');

    } catch (err) {
        console.error('Error de autenticación:', err);
        showNotification(err.message, 'error');
    }
}

function updateUIConnected() {
    usernameInput.disabled = true;
    passwordInput.disabled = true;
    loginBtn.disabled = true;
    registerBtn.disabled = true;
    messageInput.disabled = false;
    sendBtn.disabled = false;
    disconnectBtn.style.display = 'block';
    isConnected = true;
    statusSpan.textContent = 'Conectado';
    statusSpan.classList.add('connected');
}

function updateUIDisconnected() {
    usernameInput.disabled = false;
    passwordInput.disabled = false;
    passwordInput.value = '';
    loginBtn.disabled = false;
    registerBtn.disabled = false;
    messageInput.disabled = true;
    sendBtn.disabled = true;
    disconnectBtn.style.display = 'none';
    isConnected = false;
    statusSpan.textContent = 'Desconectado';
    statusSpan.classList.remove('connected');
    usersList.innerHTML = '<p class="empty-state">Conéctate para ver usuarios</p>';
    messagesContainer.innerHTML = `
        <div class="welcome-message">
            <div class="welcome-icon">👋</div>
            <h3>Bienvenido al Chat en Tiempo Real</h3>
            <p>Selecciona una sala y comienza a chatear con otros usuarios</p>
        </div>
    `;
}

// ==================== SOCKET.IO ====================

function connectSocket(token) {
    if (socket) {
        socket.disconnect();
    }

    socket = io({
        auth: { token },
        reconnection: true,
        reconnectionDelay: 1000,
        reconnectionDelayMax: 5000,
        reconnectionAttempts: 10,
        transports: ['websocket', 'polling'],
        timeout: 20000
    });

    setupSocketListeners();

    socket.emit('user_join', {
        roomId: currentRoom
    });
}

function setupSocketListeners() {
    socket.on('connect', () => {
        console.log('✅ Conectado al servidor');
        showNotification('Conectado al servidor', 'success');
        isConnected = true;
        statusSpan.textContent = 'Conectado';
        statusSpan.classList.add('connected');
        
        if (currentRoom) {
            socket.emit('user_join', { roomId: currentRoom });
        }
    });

    socket.on('disconnect', (reason) => {
        console.log('❌ Desconectado del servidor:', reason);
        if (isConnected) {
            showNotification('Desconectado del servidor', 'error');
            statusSpan.textContent = 'Desconectado';
            statusSpan.classList.remove('connected');
        }
    });

    socket.on('connect_error', (error) => {
        console.error('❌ Error de conexión:', error.message);
        showNotification('Error de conexión al servidor', 'error');
    });

    socket.on('user_joined', (data) => {
        showNotification(data.message, 'info');
        if (data.username === currentUser && data.container) {
            socketContainerId = data.container;
            updateBackendDisplay();
        }
        displaySystemMessage(data.message, data.container);
    });

    socket.on('user_left', (data) => {
        showNotification(data.message, 'info');
        displaySystemMessage(data.message);
    });

    socket.on('receive_message', (data) => {
        if (data.roomId === currentRoom) {
            const isOwn = data.username === currentUser;
            if (isOwn && data.container) {
                if (socketContainerId !== data.container) {
                    socketContainerId = data.container;
                    updateBackendDisplay();
                }
            }
            displayMessage(data.username, data.message, data.timestamp, isOwn, data.container);
        } else {
            const count = notifications.get(data.roomId) || 0;
            notifications.set(data.roomId, count + 1);
            renderRooms();

            const room = rooms.find(r => r.id === data.roomId);
            const roomName = room ? room.room_name : `Sala ${data.roomId}`;

            showNotification(`Nuevo mensaje en ${roomName}`, 'info');
        }
    });

    socket.on('room_created', (newRoom) => {
        if (!rooms.some(room => room.id === newRoom.id)) {
            rooms.push(newRoom);
            renderRooms();
        }
    });

    socket.on('users_list', (users) => {
        renderUsersList(users);
    });

    socket.on('user_typing', (data) => {
        if (data.roomId === currentRoom) {
            showTypingIndicator(data.username);
        }
    });

    socket.on('error', (data) => {
        showNotification(data.message, 'error');
    });

    socket.on('reconnect', (attemptNumber) => {
        console.log(`✅ Reconectado después de ${attemptNumber} intentos`);
        showNotification('Reconectado al servidor', 'success');
        if (currentRoom) {
            socket.emit('user_join', { roomId: currentRoom });
        }
    });

    socket.on('reconnect_attempt', (attemptNumber) => {
        console.log(`🔄 Intento de reconexión ${attemptNumber}...`);
    });

    socket.on('reconnect_failed', () => {
        console.error('❌ Falló la reconexión');
        showNotification('No se pudo reconectar al servidor', 'error');
    });
}

function disconnectUser() {
    if (socket) {
        socket.disconnect();
        socket = null;
    }

    localStorage.removeItem('chat_token');
    localStorage.removeItem('chat_username');
    currentUser = null;
    
    updateUIDisconnected();
    showNotification('Desconectado del chat', 'info');
}

// ==================== MENSAJES ====================

function sendMessage() {
    const message = messageInput.value.trim();

    if (!message) return;

    if (!socket || !isConnected) {
        showNotification('No estás conectado', 'error');
        return;
    }

    socket.emit('send_message', {
        message,
        roomId: currentRoom
    });

    messageInput.value = '';
    messageInput.focus();
}

function displayMessage(username, message, timestamp, isOwn = false, container = null) {
    const messageDiv = document.createElement('div');
    messageDiv.className = `message ${isOwn ? 'own' : 'other'}`;

    const time = new Date(timestamp).toLocaleTimeString('es-ES', {
        hour: '2-digit',
        minute: '2-digit'
    });

    const containerInfo = container ? ` <span style="opacity: 0.6; font-size: 11px;">[${container}]</span>` : '';

    messageDiv.innerHTML = `
        <div class="message-username">${escapeHtml(username)}${containerInfo}</div>
        <div class="message-bubble">${escapeHtml(message)}</div>
        <div class="message-info">${time}</div>
    `;

    messagesContainer.appendChild(messageDiv);
    scrollToBottom();
}

function displaySystemMessage(message, container = null) {
    const messageDiv = document.createElement('div');
    messageDiv.className = 'system-message';
    
    const containerInfo = container ? ` [${container}]` : '';
    messageDiv.textContent = message + containerInfo;
    
    messagesContainer.appendChild(messageDiv);
    scrollToBottom();
}

function showTypingIndicator(username) {
    typingUser.textContent = `${username} está escribiendo...`;
    typingIndicator.style.display = 'flex';

    setTimeout(() => {
        typingIndicator.style.display = 'none';
    }, 3000);
}

// ==================== UI HELPERS ====================

function renderUsersList(users) {
    usersList.innerHTML = '';

    if (users.length === 0) {
        usersList.innerHTML = '<p class="empty-state">No hay usuarios conectados</p>';
        userCount.textContent = '0 usuarios';
        return;
    }

    const uniqueUsers = [...new Set(users)];
    
    uniqueUsers.forEach(user => {
        const userItem = document.createElement('div');
        userItem.className = 'user-item';
        userItem.innerHTML = `
            <span style="margin-right: 8px;">👤</span>
            ${escapeHtml(user)}
        `;
        usersList.appendChild(userItem);
    });

    userCount.textContent = `${uniqueUsers.length} ${uniqueUsers.length === 1 ? 'usuario' : 'usuarios'}`;
}

function showNotification(message, type = 'info') {
    notification.textContent = message;
    notification.className = `notification show ${type}`;

    setTimeout(() => {
        notification.classList.remove('show');
    }, 3000);
}

function scrollToBottom() {
    messagesContainer.scrollTop = messagesContainer.scrollHeight;
}

function escapeHtml(text) {
    const map = {
        '&': '&amp;',
        '<': '&lt;',
        '>': '&gt;',
        '"': '&quot;',
        "'": '&#039;'
    };
    return text.replace(/[&<>"']/g, m => map[m]);
}