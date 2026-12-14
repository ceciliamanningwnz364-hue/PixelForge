from pathlib import Path
from tempfile import TemporaryDirectory
from PIL import Image
from playwright.sync_api import sync_playwright

with sync_playwright() as pw, TemporaryDirectory() as tmp:
    browser = pw.chromium.launch(executable_path='/usr/bin/chromium')
    p = browser.new_page(viewport={'width': 390, 'height': 844})
    errors = []
    p.on('pageerror', lambda e: errors.append(str(e)))
    p.set_content((Path(__file__).parent/'App/index.html').read_text())
    js = p.evaluate
    assert js('document.querySelectorAll("nav button").length') == 7, errors
    for i, word in enumerate(['Экспорт','Export','导出']):
        p.select_option('#lang', index=i)
        assert p.inner_text('#save') == word
    path = Path(tmp)/'photo.png'
    img = Image.new('RGB',(101,101),'black')
    img.putpixel((50,50),(255,255,255))
    img.save(path)
    p.locator('section button').first.click()
    p.set_input_files('#file',path)
    p.wait_for_function('view.width===101')
    pixel = 'Array.from(ctx.getImageData(50,50,1,1).data)'
    assert js(pixel)==[255]*4
    for i in range(10):
        p.select_option('section select',index=i)
        js("""()=>{let r=$('input[type=range]'); r.value=2;r.dispatchEvent(new Event('change'))}""")
        if i==0:
            assert js(pixel)==[10,10,10,255]
            assert js('ctx.getImageData(48,50,1,1).data[0]')==js('ctx.getImageData(50,52,1,1).data[0]')
        if i==9: assert js(pixel)[3]==5
        p.click('#back')
        assert js(pixel)==[255]*4
    p.click('#forward')
    assert js(pixel)[3]==5
    p.click('#back')
    def tool(i): p.locator('nav button').nth(i).click()
    tool(6)
    p.locator('section button').first.click()
    assert js('layers.length')==2
    tool(2)
    box=p.locator('canvas').bounding_box()
    x,y=box['x']+box['width']/2,box['y']+box['height']/2
    p.mouse.click(x,y)
    assert js(pixel)==[148,76,255,255]
    tool(3)
    p.mouse.click(x,y)
    assert js(pixel)==[255]*4
    p.click('#back')
    assert js(pixel)==[148,76,255,255]
    tool(4)
    p.once('dialog',lambda dialog:dialog.accept('Hello'))
    p.locator('section button').click()
    assert js('layers.length')==3
    p.mouse.move(x,y);p.mouse.down();p.mouse.move(x+30,y);p.mouse.up()
    assert js('active().x')>0
    with p.expect_download() as save:
        p.click('#save')
    assert Image.open(save.value.path()).size==(101,101)
    assert not errors,errors
    browser.close()
    print('PASS')
