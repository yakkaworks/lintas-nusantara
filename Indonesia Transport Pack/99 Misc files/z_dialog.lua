local function showAboutDialog()
  local dialog = GUI.createDialog{
    icon = Icon.INFO,
    title = 'About',
    width = 260,
    height = 180
  }

  local layout = dialog.content:addLayout{
    vertical = true
  }

  -- Text content
  layout:addTextFrame{
    text = [[Indonesia transport pack
By Yakka Studios.

Thanks for installing my plugin, consider supporting me at the buttons below. You could similarly get any of my free plugins there, but also tutorials on how to use my plugin.]]
  }

  -- Button row
  local buttonLine = layout:addLayout{height = 30}

  local function addButton(text, icon, link)
    buttonLine:addButton{
      text = text,
      icon = icon,
      width = buttonLine:getClientWidth() / 3 - 2,
      onClick = function()
        Runtime.setClipboard(link)
        Debug.toast(text .. ' link copied!')
      end
    }
  end

  -- Auto-generated links (edit if needed)
  addButton('Support', Icon.ACCOUNT, 'https://trakteer.id/yakkaid')
  addButton('Plugins', Icon.DOWNLOAD, 'https://trakteer.id/yakkaid/shop')
  addButton('Tutorial', Icon.PLAY, 'https://www.youtube.com/playlist?list=YOUR_PLAYLIST_ID')
end

-- Trigger example
function script:event(_, _, _, event)
  if event == Script.EVENT_TOOL_ENTER then
    GUI.get('cmdCloseTool'):click()
    showAboutDialog()
  end
endab(icon, label, id)
    tabLine:addButton{
      width = tabWidth,
      text = label,
      icon = icon,
      onClick = function()
        currentTab = id
        updateContent()
      end,
      isPressed = function()
        return currentTab == id
      end
    }
  end

  addTab(Icon.ACCOUNT, 'Support', 'support')
  addTab(Icon.PLAY, 'Tutorial', 'tutorial')
  addTab(Icon.DOWNLOAD, 'Plugins', 'plugins')

  -- Action button
  layout:addButton{
    height = 34,
    text = 'Open',
    onClick = function()
      if currentTab == 'support' then
        Runtime.openURL('https://trakteer.id/yakkaid')
      elseif currentTab == 'tutorial' then
        Runtime.openURL('https://youtube.com/playlist?list=YOUR_PLAYLIST_ID')
      elseif currentTab == 'plugins' then
        Runtime.openURL('https://trakteer.id/yakkaid/shop')
      end
    end
  }

  -- Init
  updateContent()
end


-- =========================
-- Auto open
-- =========================

function script:event(_, _, _, event)
  if event == Script.EVENT_TOOL_ENTER then
    GUI.get('cmdCloseTool'):click()
    showInfoDialog()
  end
end