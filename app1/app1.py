from flask import Flask, render_template

# ищем шаблон в общей папке /storage
app = Flask(__name__, template_folder='/storage')


@app.route('/hello')
def hello_world():
    # по имени в ответе видно, какой сервер обработал запрос
    return render_template('index.html', source_app='app1')


if __name__ == '__main__':
    # на этот порт nginx отправляет запросы
    app.run(host='0.0.0.0', port=8080)
